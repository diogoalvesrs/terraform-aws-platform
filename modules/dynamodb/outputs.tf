output "table_name" {
  description = "Nome da tabela."
  value       = aws_dynamodb_table.this.name
}

output "table_arn" {
  description = "ARN da tabela. Use em policies de IAM da aplicação."
  value       = aws_dynamodb_table.this.arn
}

output "table_id" {
  description = "ID da tabela (igual ao nome no DynamoDB)."
  value       = aws_dynamodb_table.this.id
}

output "stream_arn" {
  description = "ARN do stream. Null quando stream_enabled = false."
  value       = var.stream_enabled ? aws_dynamodb_table.this.stream_arn : null
}

output "stream_label" {
  description = "Timestamp que identifica a versão do stream. Null quando stream_enabled = false."
  value       = var.stream_enabled ? aws_dynamodb_table.this.stream_label : null
}

output "global_secondary_index_arns" {
  description = "Mapa de nome do GSI para o ARN do índice, útil em policies que precisam permitir Query no índice."
  value       = { for gsi in var.global_secondary_indexes : gsi.name => "${aws_dynamodb_table.this.arn}/index/${gsi.name}" }
}
