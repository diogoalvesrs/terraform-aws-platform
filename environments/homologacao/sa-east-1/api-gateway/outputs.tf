output "rest_api_id" {
  description = "ID da API REST."
  value       = data.aws_api_gateway_rest_api.this.id
}

output "invoke_url" {
  description = "URL de invocacao do stage do ambiente."
  value       = "https://${data.aws_api_gateway_rest_api.this.id}.execute-api.${var.aws_region}.amazonaws.com/${var.environment}"
}

output "custom_domain" {
  description = "Dominio customizado da API (o registro DNS no Route 53 nao e gerenciado aqui)."
  value       = "notifications-api.hml.example.com"
}
