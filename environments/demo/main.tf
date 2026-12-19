terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  # State in S3 with native locking. Values come from backend.hcl (see bootstrap/).
  backend "s3" {}
}

provider "aws" {
  region = var.region
  default_tags {
    tags = local.tags
  }
}

locals {
  tags = {
    Project     = var.name
    Environment = "demo"
    ManagedBy   = "terraform"
    Owner       = var.owner
  }
}

module "logging" {
  source         = "../../modules/logging"
  name           = var.name
  retention_days = var.log_retention_days
  allow_destroy  = var.allow_destroy
  tags           = local.tags
}

module "guardrails" {
  source             = "../../modules/guardrails"
  name               = var.name
  enable_guardduty   = var.enable_guardduty
  enable_securityhub = var.enable_securityhub
  tags               = local.tags
}

module "iam" {
  source                   = "../../modules/iam"
  name                     = var.name
  allowed_regions          = [var.region]
  github_oidc_provider_arn = var.github_oidc_provider_arn
  github_repository        = var.github_repository
  protected_bucket_arns    = [module.logging.log_bucket_arn]
  tags                     = local.tags
}

module "network" {
  source         = "../../modules/network"
  name           = var.name
  log_bucket_arn = module.logging.log_bucket_arn
  tags           = local.tags
}

module "budget" {
  source            = "../../modules/budget"
  name              = var.name
  monthly_limit_usd = var.monthly_budget_usd
  alert_emails      = var.budget_alert_emails
}
