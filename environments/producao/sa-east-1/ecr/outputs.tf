output "repository_url" {
  description = "URL do repositorio (usada no docker push)."
  value       = module.orders_api.repository_url
}

output "repository_arn" {
  description = "ARN do repositorio."
  value       = module.orders_api.repository_arn
}
