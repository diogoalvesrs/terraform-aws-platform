provider "aws" {
  region = "sa-east-1"
}

module "orders_api_secret" {
  source = "../../"

  secret_name = "acme/homologacao/orders-api"
  description = "Credenciais da orders-api"
  environment = "homologacao"

  # Gerado pelo Terraform: a plataforma pode inventar este valor
  random_password_keys = ["internal_api_token"]

  # Placeholder: o valor real vem do fornecedor e é gravado fora do Terraform
  initial_secret_value = {
    partner_api_key = "CHANGE_ME"
  }

  # Leitura pelo External Secrets Operator no EKS
  secrets_eks = true

  finops_service = "orders-api"
}

output "secret_arn" {
  value = module.orders_api_secret.secret_arn
}
