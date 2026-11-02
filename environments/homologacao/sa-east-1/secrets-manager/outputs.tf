output "secret_arn" {
  description = "ARN do segredo."
  value       = module.orders_api_secret.secret_arn
}

output "secret_name" {
  description = "Nome do segredo."
  value       = module.orders_api_secret.secret_name
}
