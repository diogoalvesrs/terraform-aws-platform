provider "aws" {
  region = "sa-east-1"
}

module "orders_api_ecr" {
  source = "../../"

  repository_name      = "orders-api"
  environment          = "producao"
  image_tag_mutability = "IMMUTABLE"
  finops_owner         = "payments-team"

  lifecycle_policy_rules = [
    {
      rulePriority = 1
      description  = "Mantem as 20 imagens mais recentes com prefixo v"
      selection = {
        tagStatus     = "tagged"
        tagPrefixList = ["v"]
        countType     = "imageCountMoreThan"
        countNumber   = 20
      }
      action = {
        type = "expire"
      }
    },
    {
      rulePriority = 2
      description  = "Mantem as 5 imagens mais recentes com prefixo pr"
      selection = {
        tagStatus     = "tagged"
        tagPrefixList = ["pr"]
        countType     = "imageCountMoreThan"
        countNumber   = 5
      }
      action = {
        type = "expire"
      }
    }
  ]
}

output "repository_url" {
  value = module.orders_api_ecr.repository_url
}
