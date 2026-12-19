variable "name" {
  description = "Prefix for resource names"
  type        = string
}

variable "retention_days" {
  description = "Days to keep audit logs"
  type        = number
  default     = 365
  validation {
    condition     = var.retention_days >= 90
    error_message = "Keep audit logs for at least 90 days."
  }
}

variable "allow_destroy" {
  description = "Let terraform destroy delete a non-empty log bucket (demo teardown only)"
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
