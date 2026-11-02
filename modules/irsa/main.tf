data "aws_caller_identity" "current" {}

data "aws_eks_cluster" "cluster" {
  name = var.eks_cluster_name
}

locals {
  oidc_issuer_url = data.aws_eks_cluster.cluster.identity[0].oidc[0].issuer
  oidc_issuer_id  = replace(local.oidc_issuer_url, "https://", "")
  aws_account_id  = var.aws_account_id != null ? var.aws_account_id : data.aws_caller_identity.current.account_id

  # ServiceAccounts confiáveis na trust policy.
  # Com service_account_names, confia em várias SAs (aceita curinga "*" via StringLike).
  # Sem ele, confia em uma única SA com correspondência exata (StringEquals).
  use_sa_list   = var.service_account_names != null
  sa_sub_values = local.use_sa_list ? [for sa in var.service_account_names : "system:serviceaccount:${var.namespace}:${sa}"] : ["system:serviceaccount:${var.namespace}:${var.service_account_name}"]
  sa_sub_test   = local.use_sa_list ? "StringLike" : "StringEquals"

  policy_name = var.custom_policy_name != null ? var.custom_policy_name : "${var.name}-policy-${var.environment}"
  role_name   = var.custom_role_name != null ? var.custom_role_name : "${var.name}-role-${var.environment}"
}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.name
}

################################################################################
# Trust policy: só a(s) ServiceAccount(s) do namespace podem assumir a role
################################################################################

data "aws_iam_policy_document" "trust_policy" {
  statement {
    effect = "Allow"

    principals {
      type        = "Federated"
      identifiers = ["arn:aws:iam::${local.aws_account_id}:oidc-provider/${local.oidc_issuer_id}"]
    }

    actions = ["sts:AssumeRoleWithWebIdentity"]

    condition {
      test     = local.sa_sub_test
      variable = "${local.oidc_issuer_id}:sub"
      values   = local.sa_sub_values
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer_id}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

################################################################################
# Policy customizada (opcional)
################################################################################

resource "aws_iam_policy" "this" {
  count = var.policy_json != null ? 1 : 0

  name        = local.policy_name
  description = var.policy_description != null ? var.policy_description : "IAM policy for ${var.name} - ${var.environment}"
  policy      = var.policy_json

  tags = merge(
    module.finops_tags.tags,
    { Name = var.policy_name_tag != null ? var.policy_name_tag : local.policy_name },
    var.tags
  )
}

################################################################################
# Role da ServiceAccount
################################################################################

resource "aws_iam_role" "this" {
  name               = local.role_name
  assume_role_policy = data.aws_iam_policy_document.trust_policy.json

  tags = merge(
    module.finops_tags.tags,
    { Name = var.role_name_tag != null ? var.role_name_tag : local.role_name },
    var.tags
  )

  lifecycle {
    precondition {
      condition     = var.service_account_names != null || var.service_account_name != null
      error_message = "Informe service_account_name ou service_account_names."
    }
  }
}

resource "aws_iam_role_policy_attachment" "custom_policy" {
  count = var.policy_json != null ? 1 : 0

  role       = aws_iam_role.this.name
  policy_arn = aws_iam_policy.this[0].arn
}

resource "aws_iam_role_policy_attachment" "aws_managed_policies" {
  count = length(var.aws_managed_policy_arns)

  role       = aws_iam_role.this.name
  policy_arn = var.aws_managed_policy_arns[count.index]
}
