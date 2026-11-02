output "function_name" {
  description = "Nome da funcao (consumido pela stack api-gateway)."
  value       = aws_lambda_function.this.function_name
}

output "function_arn" {
  description = "ARN da funcao (consumido pela stack api-gateway)."
  value       = aws_lambda_function.this.arn
}

output "role_arn" {
  description = "Role de execucao da funcao."
  value       = aws_iam_role.this.arn
}

output "log_group_name" {
  description = "Log group da funcao."
  value       = aws_cloudwatch_log_group.this.name
}

output "security_group_id" {
  description = "Security group da função na VPC."
  value       = aws_security_group.lambda.id
}
