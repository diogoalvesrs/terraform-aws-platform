output "valkey_endpoint" {
  description = "Endpoint primario do cache."
  value       = module.orders_api_cache.valkey_endpoint
}

output "valkey_reader_endpoint" {
  description = "Endpoint de leitura do cache."
  value       = module.orders_api_cache.valkey_reader_endpoint
}

output "valkey_port" {
  description = "Porta do cache."
  value       = module.orders_api_cache.valkey_port
}

output "valkey_security_group_id" {
  description = "Security group do cache."
  value       = module.orders_api_cache.valkey_security_group_id
}

output "valkey_internal_dns_name" {
  description = "Nome do cache na zona DNS privada da VPC."
  value       = aws_route53_record.orders_cache.fqdn
}

output "valkey_auth_secret_arn" {
  description = "ARN do segredo com o token AUTH, host e porta do cache."
  value       = aws_secretsmanager_secret.valkey_auth.arn
}

output "valkey_member_cluster_ids" {
  description = "IDs dos nos do cache (dimensao CacheClusterId dos alarmes)."
  value       = module.orders_api_cache.member_cluster_ids
}
