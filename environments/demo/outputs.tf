output "log_bucket" { value = module.logging.log_bucket_name }
output "trail_arn" { value = module.logging.trail_arn }
output "auditor_role_arn" { value = module.iam.auditor_role_arn }
output "break_glass_role_arn" { value = module.iam.break_glass_role_arn }
output "deploy_role_arn" { value = module.iam.deploy_role_arn }
output "vpc_id" { value = module.network.vpc_id }
