output "auditor_role_arn" { value = aws_iam_role.auditor.arn }
output "break_glass_role_arn" { value = aws_iam_role.break_glass.arn }
output "boundary_policy_arn" { value = aws_iam_policy.boundary.arn }
output "deploy_role_arn" { value = try(aws_iam_role.deploy[0].arn, null) }
