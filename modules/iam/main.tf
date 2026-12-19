# Least-privilege access: no IAM users with keys. People assume roles with MFA,
# the pipeline assumes a role through GitHub OIDC, capped by a permissions
# boundary.

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  account    = "arn:${local.partition}:iam::${local.account_id}:root"

  # The pipeline may only touch resources named <name>-app-*
  app = "${var.name}-app-*"
  workload_resources = [
    "arn:${local.partition}:s3:::${local.app}",
    "arn:${local.partition}:s3:::${local.app}/*",
    "arn:${local.partition}:lambda:*:${local.account_id}:function:${local.app}",
    "arn:${local.partition}:logs:*:${local.account_id}:log-group:/aws/lambda/${local.app}",
    "arn:${local.partition}:logs:*:${local.account_id}:log-group:/aws/lambda/${local.app}:*",
  ]

  discovery_actions = ["ec2:DescribeVpcs", "ec2:DescribeSubnets", "ec2:DescribeSecurityGroups", "lambda:ListFunctions"]

  require_mfa = {
    Bool            = { "aws:MultiFactorAuthPresent" = "true" }
    NumericLessThan = { "aws:MultiFactorAuthAge" = "3600" }
  }
}

# Read-only auditor, MFA required
resource "aws_iam_role" "auditor" {
  name                 = "${var.name}-auditor"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = local.account }
      Action    = "sts:AssumeRole"
      Condition = local.require_mfa
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "auditor" {
  role       = aws_iam_role.auditor.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/SecurityAudit"
}

# Break-glass admin: MFA required, short sessions, every use is in CloudTrail
resource "aws_iam_role" "break_glass" {
  name                 = "${var.name}-break-glass"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = local.account }
      Action    = "sts:AssumeRole"
      Condition = local.require_mfa
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "break_glass" {
  role       = aws_iam_role.break_glass.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AdministratorAccess"
}

# Boundary for anything the pipeline creates or uses: it can never touch IAM
# users, the audit trail, the log key, or leave the allowed regions.
resource "aws_iam_policy" "boundary" {
  name        = "${var.name}-workload-boundary"
  description = "Maximum permissions for pipeline and workload roles"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Sid      = "AllowWorkloadServices"
        Effect   = "Allow"
        Action   = concat(var.workload_actions, local.discovery_actions)
        Resource = "*"
      },
      {
        Sid    = "DenyIdentityAndAuditTampering"
        Effect = "Deny"
        Action = [
          "iam:CreateUser", "iam:CreateAccessKey", "iam:DeleteRolePermissionsBoundary",
          "iam:PutRolePermissionsBoundary", "iam:CreateLoginProfile",
          "cloudtrail:StopLogging", "cloudtrail:DeleteTrail", "cloudtrail:UpdateTrail",
          "kms:ScheduleKeyDeletion", "kms:DisableKey",
          "s3:PutAccountPublicAccessBlock", "s3:DeleteBucketPolicy"
        ]
        Resource = "*"
      },
      {
        Sid       = "DenyOtherRegions"
        Effect    = "Deny"
        NotAction = ["iam:*", "sts:*", "budgets:*", "cloudfront:*", "route53:*", "support:*"]
        Resource  = "*"
        Condition = { StringNotEquals = { "aws:RequestedRegion" = var.allowed_regions } }
      }
      ], length(var.protected_bucket_arns) == 0 ? [] : [{
        Sid      = "DenyAuditBucketChanges"
        Effect   = "Deny"
        Action   = ["s3:Delete*", "s3:Put*"]
        Resource = flatten([for b in var.protected_bucket_arns : [b, "${b}/*"]])
    }])
  })
  tags = var.tags
}

# GitHub Actions deploy role: only this repository's protected branch
resource "aws_iam_role" "deploy" {
  count                = var.github_oidc_provider_arn == null ? 0 : 1
  name                 = "${var.name}-github-deploy"
  max_session_duration = 3600
  permissions_boundary = aws_iam_policy.boundary.arn
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = var.github_oidc_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:${var.github_repository}:environment:${var.github_environment}"
        }
      }
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy" "deploy" {
  count = var.github_oidc_provider_arn == null ? 0 : 1
  name  = "workload-deploy"
  role  = aws_iam_role.deploy[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ManageOnlyWorkloadResources"
        Effect   = "Allow"
        Action   = var.workload_actions
        Resource = local.workload_resources
      },
      {
        Sid      = "ReadOnlyDiscovery"
        Effect   = "Allow"
        Action   = local.discovery_actions
        Resource = "*"
      }
    ]
  })
}
