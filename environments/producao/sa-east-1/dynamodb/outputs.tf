output "table_name" {
  description = "Nome da tabela."
  value       = module.send_attempts.table_name
}

output "table_arn" {
  description = "ARN da tabela."
  value       = module.send_attempts.table_arn
}
