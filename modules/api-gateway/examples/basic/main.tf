provider "aws" {
  region = "sa-east-1"
}

module "orders_api_gateway" {
  source = "../../"

  app_name               = "orders-api"
  environment            = "producao"
  function_name          = "acme-producao-orders-api"
  lambda_arn_integration = "arn:aws:lambda:sa-east-1:111111111111:function:acme-producao-orders-api"
  domain_name            = "orders-api.example.com"
  certificate_arn        = "arn:aws:acm:sa-east-1:111111111111:certificate/11111111-2222-3333-4444-555555555555"

  finops_owner = "platform-team"

  api_endpoints = {
    "/v1/orders/{id}" = {
      "GET"    = { private = true }
      "PUT"    = { private = true }
      "DELETE" = { private = true }
    }
    "/v1/orders/health" = {
      "GET" = { private = false }
    }
  }
}

output "invoke_url" {
  value = module.orders_api_gateway.invoke_url
}
