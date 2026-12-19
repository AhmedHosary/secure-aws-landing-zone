variable "name" { type = string }

variable "cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "az_count" {
  type    = number
  default = 2
}

variable "log_bucket_arn" {
  description = "Central log bucket for VPC flow logs"
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
