output "platform_engineers_group_id" {
  description = "ID do grupo platform-engineers no Identity Store."
  value       = aws_identitystore_group.platform_engineers.group_id
}

output "platform_operator_permission_set_arn" {
  description = "ARN do permission set PlatformOperator."
  value       = aws_ssoadmin_permission_set.platform_operator.arn
}
