variable "name" {
  type    = string
  default = "lz"
}

variable "region" {
  type    = string
  default = "eu-central-1"
}

variable "owner" {
  type    = string
  default = "security"
}

variable "log_retention_days" {
  type    = number
  default = 365
}

variable "allow_destroy" {
  description = "Allow one-command teardown of the demo, including the log bucket"
  type        = bool
  default     = true
}

variable "enable_guardduty" {
  type    = bool
  default = false
}

variable "enable_securityhub" {
  type    = bool
  default = false
}

variable "github_oidc_provider_arn" {
  type    = string
  default = null
}

variable "github_repository" {
  type    = string
  default = ""
}

variable "monthly_budget_usd" {
  type    = number
  default = 5
}

variable "budget_alert_emails" {
  type = list(string)
}
