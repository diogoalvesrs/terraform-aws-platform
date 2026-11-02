output "valkey_endpoint" {
  description = "Endpoint DNS primário (escrita) do Valkey."
  value       = aws_elasticache_replication_group.valkey.primary_endpoint_address
}

output "valkey_reader_endpoint" {
  description = "Endpoint DNS de leitura do Valkey."
  value       = aws_elasticache_replication_group.valkey.reader_endpoint_address
}

output "valkey_port" {
  description = "Porta em que o cache aceita conexões."
  value       = aws_elasticache_replication_group.valkey.port
}

output "valkey_security_group_id" {
  description = "ID do security group criado para o Valkey."
  value       = aws_security_group.valkey_sg.id
}

output "valkey_cluster_id" {
  description = "ID do replication group."
  value       = aws_elasticache_replication_group.valkey.id
}

output "cloudwatch_alarms_enabled" {
  description = "Indica se os alarmes do CloudWatch foram criados."
  value       = local.create_alarms
}

output "member_cluster_ids" {
  description = "IDs dos nós (CacheClusterId) usados nas dimensões dos alarmes."
  value       = local.member_cluster_ids
}
