# Secure AWS landing zone

A Terraform baseline for an AWS account that is secure from the first commit:
tamper-evident audit logging, least-privilege access with MFA, a private-only
network, account-wide guardrails and a budget alarm. A CI pipeline blocks
misconfigurations, leaked secrets and known CVEs, and proves every control with
unit tests that run against a mocked AWS provider (no account, no cost).

```mermaid
flowchart LR
  P[git push] --> F[fmt + validate]
  F --> T[terraform test<br/>mocked AWS]
  T --> L[TFLint]
  L --> C[Checkov + Trivy<br/>misconfig gate]
  C --> S[Gitleaks<br/>secret gate]
  S --> B[SBOM + CVE gate]
  B --> M[control map check]
  M --> A[apply by an admin<br/>with MFA]
```

## What gets built

| Area | Controls |
|---|---|
| Audit logging | Multi-region CloudTrail with log file validation, KMS key with rotation, log bucket that is private, versioned, TLS-only, with retention and Glacier tiering |
| Identity | No IAM users. Auditor (read-only) and break-glass admin roles require MFA and expire after one hour. Workload pipeline uses GitHub OIDC (no stored keys), trusted only from one repository's protected environment, capped by a permissions boundary |
| Permissions boundary | Denies creating users or access keys, stopping or changing CloudTrail, deleting the log key, changing the audit bucket, and any region except the allowed ones |
| Network | VPC with private subnets only, no internet gateway, default security group with no rules, NACL without admin ports, S3 gateway endpoint, flow logs to the central bucket |
| Guardrails | Account-level S3 public access block, EBS encryption by default, public AMI sharing blocked, strong password policy, IAM Access Analyzer. GuardDuty and Security Hub are one variable away (off by default for cost) |
| Cost | Monthly budget with alerts at 50% actual and 100% forecast, one-command teardown |

Each control is mapped to ISO/IEC 27001:2022 Annex A and the Saudi NCA
Essential Cybersecurity Controls in [docs/controls.md](docs/controls.md). CI
fails if the mapping points to a resource or test that no longer exists.

## The pipeline

| Gate | Tool | Fails the build when |
|---|---|---|
| Correctness | `terraform fmt`, `validate` | formatting drifts or the config is invalid |
| Behavior | `terraform test` with `mock_provider` | any of the 10 control tests fails (e.g. a role loses its MFA condition) |
| Lint | TFLint with the AWS ruleset | invalid instance types, deprecated syntax, unused declarations |
| Misconfiguration | Checkov, Trivy config | any finding without a written justification in the code |
| Secrets | Gitleaks over the full history | a key or token is committed |
| Supply chain | Trivy (CycloneDX SBOM, CVE scan) | a dependency has a fixable HIGH or CRITICAL CVE |
| Compliance drift | `tools/control_report.py` | the control map is out of date |

Checkov exceptions are written next to the resource with the reason, for
example why the log bucket does not log access to itself.

## Deploy to your own account

The baseline changes IAM and the audit trail, so a person applies it, using an
admin session with MFA. Workloads later deploy through the OIDC role.
Expected cost with defaults: around 1 USD a month (KMS key, S3 storage); the
first CloudTrail trail is free.

```bash
# 1. one-time: state bucket and GitHub OIDC provider
cd bootstrap && terraform init && terraform apply

# 2. baseline
cd ../environments/demo
cp backend.hcl.example backend.hcl            # set the bucket from step 1
cp terraform.tfvars.example terraform.tfvars  # set your alert e-mail
terraform init -backend-config=backend.hcl
terraform plan
terraform apply

# 3. teardown
terraform destroy
```

Run the tests locally, no AWS account needed:

```bash
terraform -chdir=environments/demo init -backend=false
terraform -chdir=environments/demo test
```

## Layout

```
bootstrap/            state bucket + GitHub OIDC provider (run once)
modules/logging/      CloudTrail, KMS, log bucket
modules/guardrails/   account-wide settings
modules/iam/          MFA roles, permissions boundary, OIDC deploy role
modules/network/      private VPC, flow logs
modules/budget/       budget alerts
environments/demo/    root module and its tests
compliance/           control catalog (YAML)
tools/                control map checker
```

## Scope

Single account on purpose, so anyone can deploy it for about a dollar. A
multi-account setup would add AWS Organizations with service control policies
carrying the boundary's deny rules, a dedicated log archive account and
delegated GuardDuty and Security Hub administration.

## License

MIT
