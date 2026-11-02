# Repositorio de imagens do orders-api com tags imutaveis, scan no push e
# limpeza automatica de imagens antigas.
module "orders_api" {
  source = "../../../../modules/ecr"

  repository_name      = "acme/orders-api"
  environment          = var.environment
  image_tag_mutability = "IMMUTABLE"
  scan_on_push         = true
  encryption_type      = "AES256"

  lifecycle_policy_rules = [
    {
      rulePriority = 1
      description  = "Remove imagens sem tag (mantem no maximo 5)"
      selection = {
        tagStatus     = "untagged"
        tagPrefixList = []
        countType     = "imageCountMoreThan"
        countNumber   = 5
      }
      action = { type = "expire" }
    },
    {
      rulePriority = 2
      description  = "Mantem apenas as ultimas versoes publicadas"
      selection = {
        tagStatus     = "tagged"
        tagPrefixList = ["v"]
        countType     = "imageCountMoreThan"
        countNumber   = var.images_to_keep
      }
      action = { type = "expire" }
    },
  ]

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
