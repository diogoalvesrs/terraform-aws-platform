output "secret_arn" {
  description = "ARN do secret."
  value       = aws_secretsmanager_secret.this.arn
}

output "secret_id" {
  description = "ID do secret."
  value       = aws_secretsmanager_secret.this.id
}

output "secret_name" {
  description = "Nome do secret."
  value       = aws_secretsmanager_secret.this.name
}

output "secret_version_id" {
  description = "ID da versão inicial (null se não criada)."
  value       = var.create_initial_version ? aws_secretsmanager_secret_version.this[0].version_id : null
}
