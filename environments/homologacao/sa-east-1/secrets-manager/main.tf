# Segredo do orders-api. O Terraform cria apenas o container do segredo; o
# valor e preenchido fora do codigo (console ou CLI) e nunca entra no estado.
module "orders_api_secret" {
  source = "../../../../modules/secrets-manager"

  secret_name             = "acme/homologacao/orders-api"
  description             = "Configuracoes sensiveis do orders-api em homologacao"
  recovery_window_in_days = var.recovery_window_in_days

  # Sem versao inicial: nenhum valor e gravado pelo Terraform.
  create_initial_version = false

  # Resource policy: so administradores e a role do Terraform gerenciam; o
  # External Secrets Operator do EKS tem leitura.
  management_policy = true
  secrets_eks       = true

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
