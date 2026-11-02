module "tags" {
  source = "../../"

  raw_environment = "prod"
  finops_service  = "orders-api"
  finops_workload = "orders-api"
}

# Resultado esperado:
# {
#   Environment = "producao"
#   Owner       = "platform-team"
#   CostCenter  = "platform"
#   ManagedBy   = "terraform"
#   Repository  = "terraform-aws-platform"
#   Service     = "orders-api"
#   Workload    = "orders-api"
# }
output "tags" {
  value = module.tags.tags
}
