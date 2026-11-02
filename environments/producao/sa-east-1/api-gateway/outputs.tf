output "rest_api_id" {
  description = "ID da API REST."
  value       = data.aws_api_gateway_rest_api.this.id
}

output "invoke_url" {
  description = "URL de invocacao do stage do ambiente (endpoint REGIONAL, aceita só chamadas vindas do IP do NAT do ambiente)."
  value       = "https://${data.aws_api_gateway_rest_api.this.id}.execute-api.${var.aws_region}.amazonaws.com/${var.environment}"
}

output "allowed_source_cidr" {
  description = "Origem liberada na resource policy da API (IP do NAT do ambiente)."
  value       = local.nat_source_cidr
}
