################################################################################
# Identidade do provider: resolve a role IAM usada pelo Terraform
################################################################################

data "aws_caller_identity" "current" {}

data "aws_iam_session_context" "current" {
  arn = data.aws_caller_identity.current.arn
}

locals {
  account_id     = data.aws_caller_identity.current.account_id
  terraform_role = data.aws_iam_session_context.current.issuer_arn

  # Roles do IAM Identity Center ficam em role/aws-reserved/sso.amazonaws.com/...
  # com sufixo aleatório; o * inicial cobre esse caminho.
  sso_admin_pattern        = "arn:aws:iam::${local.account_id}:role/*AWSReservedSSO_AdministratorAccess_*"
  external_secrets_pattern = "arn:aws:iam::${local.account_id}:role/*external-secrets-secrets-manager*"

  # A role do Terraform só gerencia o segredo (metadados, policy, tags,
  # exclusão). Ler o valor (GetSecretValue) fica de fora, exceto quando o
  # módulo cria a versão inicial: o refresh de aws_secretsmanager_secret_version
  # lê o valor de volta.
  terraform_management_actions = [
    "secretsmanager:CreateSecret",
    "secretsmanager:DescribeSecret",
    "secretsmanager:UpdateSecret",
    "secretsmanager:DeleteSecret",
    "secretsmanager:RestoreSecret",
    "secretsmanager:PutSecretValue",
    "secretsmanager:UpdateSecretVersionStage",
    "secretsmanager:ListSecretVersionIds",
    "secretsmanager:GetResourcePolicy",
    "secretsmanager:PutResourcePolicy",
    "secretsmanager:DeleteResourcePolicy",
    "secretsmanager:ValidateResourcePolicy",
    "secretsmanager:TagResource",
    "secretsmanager:UntagResource",
    "secretsmanager:RotateSecret",
    "secretsmanager:CancelRotateSecret",
  ]
  terraform_actions = concat(
    local.terraform_management_actions,
    var.create_initial_version ? ["secretsmanager:GetSecretValue"] : []
  )

  read_only_actions = [
    "secretsmanager:GetSecretValue",
    "secretsmanager:DescribeSecret",
    "secretsmanager:GetResourcePolicy",
    "secretsmanager:ListSecretVersionIds",
  ]

  # Conteúdo inicial: placeholders informados + chaves geradas aleatoriamente.
  # Nenhum valor real de segredo passa pelo código.
  initial_secret_string = jsonencode(merge(
    var.initial_secret_value,
    { for k in var.random_password_keys : k => random_password.generated[k].result }
  ))
}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = replace(lower(var.secret_name), "/[^a-z0-9-]/", "-")
}

################################################################################
# Resource policy (management_policy = true, padrão)
# Regras:
#   - AWSReservedSSO_AdministratorAccess: acesso total
#   - Role do Terraform (detectada pelo provider): só ações de gestão, sem ler o
#     valor (GetSecretValue negado explicitamente, a menos que o módulo crie a
#     versão inicial)
#   - *external-secrets-secrets-manager*: somente leitura (quando secrets_eks = true)
#   - readonly_principal_patterns: somente leitura (padrões de ARN, ex.: roles SSO)
#   - additional_principals: statements extras com ações explícitas
#   - Qualquer outro principal: negado explicitamente
################################################################################

data "aws_iam_policy_document" "management" {
  count = var.management_policy ? 1 : 0

  # Statements extras informados pela stack (ex.: perímetro de rede).
  source_policy_documents = var.additional_policy_json != null ? [var.additional_policy_json] : []

  statement {
    sid    = "AllowAdminFullAccess"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    actions   = ["secretsmanager:*"]
    resources = ["*"]
    condition {
      test     = "StringLike"
      variable = "aws:PrincipalArn"
      values   = [local.sso_admin_pattern]
    }
  }

  statement {
    sid    = "AllowTerraformManagement"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = [local.terraform_role]
    }
    actions   = local.terraform_actions
    resources = ["*"]
  }

  # Na mesma conta a policy de identidade da role do Terraform (ampla) bastaria
  # para ler o valor; só um Deny explícito no recurso impede.
  dynamic "statement" {
    for_each = var.create_initial_version ? [] : [1]
    content {
      sid    = "DenyTerraformReadValue"
      effect = "Deny"
      principals {
        type        = "AWS"
        identifiers = ["*"]
      }
      actions   = ["secretsmanager:GetSecretValue"]
      resources = ["*"]
      condition {
        test     = "ArnEquals"
        variable = "aws:PrincipalArn"
        values   = [local.terraform_role]
      }
    }
  }

  dynamic "statement" {
    for_each = var.secrets_eks ? [1] : []
    content {
      sid    = "AllowExternalSecretsReadOnly"
      effect = "Allow"
      principals {
        type        = "AWS"
        identifiers = ["*"]
      }
      actions   = local.read_only_actions
      resources = ["*"]
      condition {
        test     = "StringLike"
        variable = "aws:PrincipalArn"
        values   = [local.external_secrets_pattern]
      }
    }
  }

  dynamic "statement" {
    for_each = length(var.readonly_principal_patterns) > 0 ? [1] : []
    content {
      sid    = "AllowReadOnlyPrincipalPatterns"
      effect = "Allow"
      principals {
        type        = "AWS"
        identifiers = ["*"]
      }
      actions   = local.read_only_actions
      resources = ["*"]
      condition {
        test     = "StringLike"
        variable = "aws:PrincipalArn"
        values   = var.readonly_principal_patterns
      }
    }
  }

  dynamic "statement" {
    for_each = var.additional_principals
    content {
      sid    = statement.value.sid
      effect = "Allow"
      principals {
        type        = "AWS"
        identifiers = statement.value.role_arns
      }
      actions   = statement.value.actions
      resources = ["*"]
    }
  }

  statement {
    sid    = "DenyOtherPrincipals"
    effect = "Deny"
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    actions   = ["secretsmanager:*"]
    resources = ["*"]
    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values = concat(
        [local.terraform_role],
        flatten([for p in var.additional_principals : p.role_arns])
      )
    }
    condition {
      test     = "StringNotLike"
      variable = "aws:PrincipalArn"
      values = concat(
        [local.sso_admin_pattern],
        var.secrets_eks ? [local.external_secrets_pattern] : [],
        var.readonly_principal_patterns
      )
    }
  }
}

################################################################################
# Secret
################################################################################

resource "aws_secretsmanager_secret" "this" {
  name                    = var.secret_name
  description             = var.description
  recovery_window_in_days = var.recovery_window_in_days
  kms_key_id              = var.kms_key_id

  tags = merge(
    var.tags,
    module.finops_tags.tags,
    { Name = var.secret_name }
  )
}

resource "aws_secretsmanager_secret_policy" "this" {
  count      = var.management_policy ? 1 : 0
  secret_arn = aws_secretsmanager_secret.this.arn
  policy     = data.aws_iam_policy_document.management[0].json
}

################################################################################
# Versão inicial (opcional)
################################################################################

resource "random_password" "generated" {
  for_each = toset(var.random_password_keys)

  length           = var.random_password_length
  special          = true
  override_special = "_-.~"
}

resource "aws_secretsmanager_secret_version" "this" {
  count         = var.create_initial_version ? 1 : 0
  secret_id     = aws_secretsmanager_secret.this.id
  secret_string = local.initial_secret_string

  lifecycle {
    # Depois da criação, os valores reais são gravados fora do Terraform
    # (console, CLI ou pipeline). O Terraform não sobrescreve.
    ignore_changes = [secret_string]
  }
}
