# Unit tests for the landing zone. They run with a mocked AWS provider:
# no account, no credentials, no cost. `terraform test` from environments/demo.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }
  mock_data "aws_availability_zones" {
    defaults = { names = ["eu-central-1a", "eu-central-1b", "eu-central-1c"] }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::lz-audit-logs-123456789012" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-central-1:123456789012:key/mock" }
  }
  mock_resource "aws_iam_policy" {
    defaults = { arn = "arn:aws:iam::123456789012:policy/lz-workload-boundary" }
  }
}

variables {
  budget_alert_emails = ["alerts@example.com"]
}

run "audit_logging_is_tamper_evident" {
  command = apply

  assert {
    condition     = module.logging.trail_arn != null
    error_message = "CloudTrail must exist"
  }
}

run "cloudtrail_settings" {
  module {
    source = "../../modules/logging"
  }

  variables {
    name = "lz"
  }
  command = plan

  assert {
    condition     = aws_cloudtrail.this.is_multi_region_trail
    error_message = "Trail must cover all regions"
  }
  assert {
    condition     = aws_cloudtrail.this.enable_log_file_validation
    error_message = "Log file validation (digest files) must be on"
  }
  assert {
    condition     = aws_cloudtrail.this.include_global_service_events
    error_message = "Global service events (IAM, STS) must be logged"
  }
  assert {
    condition     = aws_kms_key.logs.enable_key_rotation
    error_message = "KMS key rotation must be on"
  }
}

run "log_bucket_is_private_and_encrypted" {
  module {
    source = "../../modules/logging"
  }

  variables {
    name = "lz"
  }
  command = apply

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.logs.block_public_acls,
      aws_s3_bucket_public_access_block.logs.block_public_policy,
      aws_s3_bucket_public_access_block.logs.ignore_public_acls,
      aws_s3_bucket_public_access_block.logs.restrict_public_buckets,
    ])
    error_message = "Log bucket must block every kind of public access"
  }
  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.logs.rule).apply_server_side_encryption_by_default).sse_algorithm == "aws:kms"
    error_message = "Log bucket must use KMS encryption"
  }
  assert {
    condition     = aws_s3_bucket_versioning.logs.versioning_configuration[0].status == "Enabled"
    error_message = "Log bucket must be versioned"
  }
  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.logs.policy).Statement :
      s.Effect == "Deny" && try(s.Condition.Bool["aws:SecureTransport"], "") == "false"
    ])
    error_message = "Log bucket policy must deny non-TLS access"
  }
}

run "account_guardrails" {
  module {
    source = "../../modules/guardrails"
  }

  variables {
    name = "lz"
  }
  command = plan

  assert {
    condition     = aws_s3_account_public_access_block.this.restrict_public_buckets
    error_message = "Account-level S3 public access block must be on"
  }
  assert {
    condition     = aws_ebs_encryption_by_default.this.enabled
    error_message = "EBS encryption by default must be on"
  }
  assert {
    condition     = aws_iam_account_password_policy.this.minimum_password_length >= 14
    error_message = "Password policy must require 14+ characters"
  }
  assert {
    condition     = length(aws_guardduty_detector.this) == 0
    error_message = "Paid services stay off by default (cost)"
  }
}

run "human_roles_require_mfa" {
  module {
    source = "../../modules/iam"
  }

  variables {
    name            = "lz"
    allowed_regions = ["eu-central-1"]
  }
  command = apply

  assert {
    condition = alltrue([
      for r in [aws_iam_role.auditor, aws_iam_role.break_glass] :
      jsondecode(r.assume_role_policy).Statement[0].Condition.Bool["aws:MultiFactorAuthPresent"] == "true"
    ])
    error_message = "Every human role must require MFA"
  }
}

run "boundary_blocks_audit_tampering" {
  module {
    source = "../../modules/iam"
  }

  variables {
    name                  = "lz"
    allowed_regions       = ["eu-central-1"]
    protected_bucket_arns = ["arn:aws:s3:::lz-audit-logs-123456789012"]
  }
  command = apply

  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_policy.boundary.policy).Statement :
      s.Effect == "Deny" && contains(try(s.Action, []), "cloudtrail:StopLogging") && contains(try(s.Action, []), "iam:CreateAccessKey")
    ])
    error_message = "Boundary must deny stopping CloudTrail and creating access keys"
  }
  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_policy.boundary.policy).Statement :
      s.Sid == "DenyAuditBucketChanges"
    ])
    error_message = "Boundary must protect the audit log bucket"
  }
}

run "no_deploy_role_without_oidc" {
  module {
    source = "../../modules/iam"
  }

  variables {
    name            = "lz"
    allowed_regions = ["eu-central-1"]
  }
  command = plan

  assert {
    condition     = length(aws_iam_role.deploy) == 0
    error_message = "No deploy role unless the GitHub OIDC provider is given"
  }
}

run "deploy_role_is_scoped_to_one_repo_environment" {
  module {
    source = "../../modules/iam"
  }
  command = apply

  variables {
    github_oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    github_repository        = "example/secure-aws-landing-zone"
    name                     = "lz"
    allowed_regions          = ["eu-central-1"]
  }

  assert {
    condition     = jsondecode(aws_iam_role.deploy[0].assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:example/secure-aws-landing-zone:environment:production"
    error_message = "Deploy role must trust only the protected production environment of this repository"
  }
  assert {
    condition     = aws_iam_role.deploy[0].permissions_boundary != null
    error_message = "Deploy role must carry the permissions boundary"
  }
}

run "wildcard_admin_rejected_for_workloads" {
  command = plan

  module {
    source = "../../modules/iam"
  }

  variables {
    name             = "lz"
    allowed_regions  = ["eu-central-1"]
    workload_actions = ["*"]
  }

  expect_failures = [var.workload_actions]
}

run "network_is_private_only" {
  module {
    source = "../../modules/network"
  }

  variables {
    name           = "lz"
    log_bucket_arn = "arn:aws:s3:::lz-audit-logs-123456789012"
  }
  command = apply

  assert {
    condition     = alltrue([for s in aws_subnet.private : s.map_public_ip_on_launch == false])
    error_message = "Subnets must not assign public IPs"
  }
  assert {
    condition     = length(aws_default_security_group.this.ingress) == 0 && length(aws_default_security_group.this.egress) == 0
    error_message = "Default security group must have no rules"
  }
  assert {
    condition     = aws_flow_log.this.traffic_type == "ALL"
    error_message = "VPC flow logs must capture all traffic"
  }
}
