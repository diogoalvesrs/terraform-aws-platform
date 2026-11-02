output "repository_url" {
  description = "URL do repositório."
  value       = aws_ecr_repository.this.repository_url
}

output "ecr_repository_url" {
  description = "URL do repositório (alias mantido por compatibilidade)."
  value       = aws_ecr_repository.this.repository_url
}

output "repository_arn" {
  description = "ARN do repositório."
  value       = aws_ecr_repository.this.arn
}

output "repository_name" {
  description = "Nome do repositório."
  value       = aws_ecr_repository.this.name
}

output "repository_registry_id" {
  description = "ID do registry (conta) onde o repositório foi criado."
  value       = aws_ecr_repository.this.registry_id
}
