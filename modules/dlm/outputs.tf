output "policy_id" {
  description = "ID da política DLM."
  value       = aws_dlm_lifecycle_policy.this.id
}

output "policy_arn" {
  description = "ARN da política DLM."
  value       = aws_dlm_lifecycle_policy.this.arn
}

output "iam_role_arn" {
  description = "ARN da role IAM usada pelo DLM (criada ou informada)."
  value       = local.execution_role_arn
}

output "iam_role_name" {
  description = "Nome da role IAM criada pelo módulo (null quando execution_role_arn é informado)."
  value       = var.execution_role_arn == null ? aws_iam_role.dlm[0].name : null
}
