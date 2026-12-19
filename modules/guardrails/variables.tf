variable "name" { type = string }

variable "enable_guardduty" {
  description = "Turn on GuardDuty threat detection (paid after the free trial)"
  type        = bool
  default     = false
}

variable "enable_securityhub" {
  description = "Turn on Security Hub with default standards (paid after the free trial)"
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
