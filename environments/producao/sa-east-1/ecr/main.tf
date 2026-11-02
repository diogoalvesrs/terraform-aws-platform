# Repositorio de imagens do orders-api com tags imutaveis, scan no push e
# limpeza automatica de imagens antigas.

data "aws_caller_identity" "current" {}

locals {
  # Role do GitHub Actions (stack global/iam) que publica as imagens. Os runners
  # ficam fora da VPC, então ela também fica fora do perímetro de rede.
  github_deploy_role_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/acme-producao-github-deploy"

  # Endpoints de interface do ECR (ecr.api e ecr.dkr) criados pela stack network.
  ecr_endpoint_ids = [
    for service, id in data.terraform_remote_state.network.outputs.interface_endpoint_ids : id
    if startswith(service, "ecr.")
  ]
}

# Perímetro de rede: o repositório só aceita chamadas pelos endpoints ecr.api e
# ecr.dkr do ambiente OU vindas do IP fixo do NAT único. Normalmente os nós do
# EKS fazem o pull pelos endpoints (as camadas vêm do S3 pelo endpoint de
# gateway); o NAT cobre o caso de a zona dos endpoints ficar indisponível.
# As condições do Deny são combinadas com E: só nega quando a chamada não veio
# dos endpoints, nem do NAT, nem das roles de exceção. Ficam de fora a role do
# Terraform e a role de deploy do GitHub Actions, que rodam fora da VPC.
# Policy de repositório do ECR não leva Resource: vale para o próprio repositório.
data "aws_iam_policy_document" "repository_policy" {
  statement {
    sid     = "DenyOutsideEcrEndpointsAndNat"
    effect  = "Deny"
    actions = ["ecr:*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "StringNotEquals"
      variable = "aws:SourceVpce"
      values   = local.ecr_endpoint_ids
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
