output "rest_api_id" {
  description = "ID da API REST."
  value       = aws_api_gateway_rest_api.this.id
}

output "rest_api_execution_arn" {
  description = "Execution ARN da API (base para permissões de invocação)."
  value       = aws_api_gateway_rest_api.this.execution_arn
}

output "stage_name" {
  description = "Nome do stage publicado."
  value       = aws_api_gateway_stage.this.stage_name
}

output "invoke_url" {
  description = "URL de invocação do stage (endpoint execute-api)."
  value       = aws_api_gateway_stage.this.invoke_url
}

output "api_key_id" {
  description = "ID da API key criada."
  value       = aws_api_gateway_api_key.this.id
}

output "api_key_value" {
  description = "Valor da API key (sensível)."
  value       = aws_api_gateway_api_key.this.value
  sensitive   = true
}

output "usage_plan_id" {
  description = "ID do usage plan."
  value       = aws_api_gateway_usage_plan.this.id
}

output "custom_domain_regional_domain_name" {
  description = "Domínio regional para apontar o registro DNS (null sem domínio customizado)."
  value       = try(aws_api_gateway_domain_name.this[0].regional_domain_name, null)
}

output "custom_domain_regional_zone_id" {
  description = "Hosted zone ID do domínio regional, para registro alias no Route 53 (null sem domínio customizado)."
  value       = try(aws_api_gateway_domain_name.this[0].regional_zone_id, null)
}
