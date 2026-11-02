# API REST do servico notifications com integracao proxy na Lambda da stack
# lambda. Rotas marcadas como private exigem API key (usage plan criado pelo
# modulo). Aplique a stack lambda antes desta.
data "terraform_remote_state" "lambda" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-222222222222"
    key    = "environments/homologacao/sa-east-1/lambda/terraform.tfstate"
    region = "sa-east-1"
  }
}

# Certificado regional (sa-east-1) ja emitido para o dominio do ambiente.
data "aws_acm_certificate" "api" {
  domain      = "*.hml.example.com"
  statuses    = ["ISSUED"]
  most_recent = true
}

module "notifications_api" {
  source = "../../../../modules/api-gateway"

  app_name    = "notifications-api"
  environment = var.environment

  lambda_arn_integration = data.terraform_remote_state.lambda.outputs.function_arn
  function_name          = data.terraform_remote_state.lambda.outputs.function_name

  api_endpoints = {
    "/v1/health" = {
      "GET" = { private = false }
    }
    "/v1/notifications" = {
      "GET"  = { private = true }
      "POST" = { private = true }
    }
  }

  domain_name     = "notifications-api.hml.example.com"
  certificate_arn = data.aws_acm_certificate.api.arn

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "notifications"
  finops_workload    = "notifications"
  finops_cost_center = var.finops_cost_center
}

# O modulo nomeia a API como "<environment>-<app_name>"; a busca abaixo expoe
# o ID e a URL de invocacao nos outputs da stack.
data "aws_api_gateway_rest_api" "this" {
  name = "${var.environment}-notifications-api"

  depends_on = [module.notifications_api]
}
