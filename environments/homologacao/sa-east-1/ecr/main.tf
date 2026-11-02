# Repositorio de imagens do orders-api com tags imutaveis, scan no push e
# limpeza automatica de imagens antigas.

data "aws_caller_identity" "current" {}

locals {
  # Role do GitHub Actions (stack global/iam) que publica as imagens. Os runners
  # ficam fora da VPC, então ela também fica fora do perímetro de rede.
  github_deploy_role_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/acme-homologacao-github-deploy"
}

# Perímetro de rede: homologação não tem endpoints de interface (FinOps), então
# os nós do EKS fazem o pull pelo NAT único (as camadas vêm do S3 pelo endpoint
# de gateway). O repositório só aceita chamadas vindas do IP fixo do NAT.
# Ficam de fora a role do Terraform e a role de deploy do GitHub Actions, que
# rodam fora da VPC.
# Policy de repositório do ECR não leva Resource: vale para o próprio repositório.
data "aws_iam_policy_document" "repository_policy" {
  statement {
    sid     = "DenyOutsideNat"
    effect  = "Deny"
    actions = ["ecr:*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "NotIpAddress"
      variable = "aws:SourceIp"
      values   = ["${data.terraform_remote_state.network.outputs.nat_public_ip}/32"]
    }

    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = [var.terraform_role_arn, local.github_deploy_role_arn]
    }
  }
}

module "orders_api" {
  source = "../../../../modules/ecr"

  repository_name      = "acme/orders-api"
  environment          = var.environment
  image_tag_mutability = "IMMUTABLE"
  scan_on_push         = true
  encryption_type      = "AES256"

  repository_policy = data.aws_iam_policy_document.repository_policy.json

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
