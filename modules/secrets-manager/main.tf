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

  sso_admin_pattern        = "arn:aws:iam::${local.account_id}:role/*AWSReservedSSO_Administrator_*"
  external_secrets_pattern = "arn:aws:iam::${local.account_id}:role/*external-secrets-secrets-manager*"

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
#   - AWSReservedSSO_Administrator: acesso total
#   - Role do Terraform (detectada pelo provider): acesso total
#   - *external-secrets-secrets-manager*: somente leitura (quando secrets_eks = true)
#   - readonly_principal_patterns: somente leitura (padrões de ARN, ex.: roles SSO)
#   - additional_principals: statements extras com ações explícitas
#   - Qualquer outro principal: negado explicitamente
################################################################################

data "aws_iam_policy_document" "management" {
  count = var.management_policy ? 1 : 0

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
    sid    = "AllowTerraformFullAccess"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = [local.terraform_role]
    }
    actions   = ["secretsmanager:*"]
    resources = ["*"]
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
