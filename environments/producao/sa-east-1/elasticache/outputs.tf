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
