variable "name" { type = string }

variable "allowed_regions" {
  description = "Regions workloads may use"
  type        = list(string)
}

variable "workload_actions" {
  description = "Service actions the pipeline may use for workloads"
  type        = list(string)
  default = [
    "s3:CreateBucket", "s3:DeleteBucket", "s3:GetBucket*", "s3:PutBucketTagging", "s3:PutBucketVersioning",
    "s3:PutEncryptionConfiguration", "s3:PutBucketPublicAccessBlock", "s3:GetObject", "s3:PutObject", "s3:ListBucket",
    "lambda:CreateFunction", "lambda:UpdateFunctionCode", "lambda:UpdateFunctionConfiguration",
    "lambda:GetFunction", "lambda:DeleteFunction", "lambda:TagResource",
    "logs:CreateLogGroup", "logs:PutRetentionPolicy", "logs:DescribeLogGroups"
  ]
  validation {
    condition     = !contains(var.workload_actions, "*") && !contains(var.workload_actions, "iam:*")
    error_message = "Wildcard admin or iam:* is not allowed for workloads."
  }
}

variable "github_oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider (from bootstrap). Null = no deploy role."
  type        = string
  default     = null
}

variable "github_repository" {
  description = "owner/repo allowed to deploy"
  type        = string
  default     = ""
}

variable "github_environment" {
  description = "GitHub environment that must be used (protected, with required reviewers)"
  type        = string
  default     = "production"
}

variable "protected_bucket_arns" {
  description = "Buckets (e.g. the audit log bucket) that workloads may never change"
  type        = list(string)
  default     = []
}

variable "tags" {
  type    = map(string)
  default = {}
}
