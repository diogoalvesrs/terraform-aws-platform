# Tabela de tentativas de envio do servico notifications. Itens expiram por
# TTL. Em homologacao, sem PITR e sem protecao contra exclusao (FinOps).

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  table_name = "acme-homologacao-notifications-send-attempts"
  table_arn  = "arn:aws:dynamodb:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:table/${local.table_name}"
}

# Perímetro de rede: a tabela só aceita chamadas que passem pelo endpoint de
# gateway do DynamoDB no ambiente (gratuito; não há endpoint de interface).
# A role do Terraform fica de fora porque roda fora da VPC.
# A role do Terraform só gerencia a tabela (DescribeTable, UpdateTable, tags,
# PITR, TTL, policy): ler ou gravar itens é negado explicitamente, porque na
# mesma conta a policy de identidade dela bastaria para acessar os dados.
data "aws_iam_policy_document" "table_policy" {
  statement {
    sid    = "DenyTerraformItemData"
    effect = "Deny"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:BatchGetItem",
      "dynamodb:Query",
      "dynamodb:Scan",
      "dynamodb:PutItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
      "dynamodb:BatchWriteItem",
      "dynamodb:ConditionCheckItem",
      "dynamodb:PartiQLSelect",
      "dynamodb:PartiQLInsert",
      "dynamodb:PartiQLUpdate",
      "dynamodb:PartiQLDelete",
    ]
    resources = [local.table_arn, "${local.table_arn}/index/*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:PrincipalArn"
      values   = [var.terraform_role_arn]
    }
  }

  statement {
    sid       = "DenyOutsideGatewayEndpoint"
    effect    = "Deny"
    actions   = ["dynamodb:*"]
    resources = [local.table_arn, "${local.table_arn}/index/*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "StringNotEquals"
      variable = "aws:SourceVpce"
      values   = [data.terraform_remote_state.network.outputs.gateway_endpoint_ids["dynamodb"]]
    }

    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = [var.terraform_role_arn]
    }
  }
}

module "send_attempts" {
  source = "../../../../modules/dynamodb"

  table_name   = local.table_name
  app_local    = var.environment
  billing_mode = "PAY_PER_REQUEST"

  hash_key  = "message_id"
  range_key = "attempt_number"

  attributes = [
    { name = "message_id", type = "S" },
    { name = "attempt_number", type = "N" },
    { name = "recipient_id", type = "S" },
  ]

  global_secondary_indexes = [
    {
      name            = "recipient-index"
      hash_key        = "recipient_id"
      range_key       = "attempt_number"
      projection_type = "KEYS_ONLY"
    }
  ]

  ttl_attribute_name = "expires_at"
  # Homologacao sem PITR (cobrado por GB): os dados sao de teste e expiram por TTL.
  point_in_time_recovery_enabled = false
  deletion_protection_enabled    = var.deletion_protection_enabled

  resource_policy = data.aws_iam_policy_document.table_policy.json

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "notifications"
  finops_workload    = "notifications"
  finops_cost_center = var.finops_cost_center
}
