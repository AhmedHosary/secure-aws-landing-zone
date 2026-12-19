variable "name" { type = string }

variable "monthly_limit_usd" {
  type    = number
  default = 5
}

variable "alert_emails" {
  type = list(string)
  validation {
    condition     = length(var.alert_emails) > 0
    error_message = "Give at least one address for budget alerts."
  }
}
