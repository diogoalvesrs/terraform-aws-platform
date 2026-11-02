# Segredo do orders-api. O Terraform cria apenas o container do segredo; o
# valor e preenchido fora do codigo (console ou CLI) e nunca entra no estado.

data "aws_caller_identity" "current" {}

# Perímetro de rede: o valor do segredo só pode ser lido por quem sai pelo NAT
# do ambiente (orders-api no EKS via IRSA ou em EC2). Não há endpoint de
# interface do Secrets Manager (FinOps): o tráfego sai pelo NAT único, então a
# condição usa aws:SourceIp com o IP fixo do NAT (output nat_public_ip da stack
# network). A role do Terraform fica de fora porque roda fora da VPC (e, de todo
# modo, a policy do módulo nega a ela o GetSecretValue). A escrita do valor
# (PutSecretValue) pelos administradores continua liberada pela policy do
# módulo, já que o valor é preenchido fora do código.
data "aws_iam_policy_document" "network_perimeter" {
  statement {
    sid       = "DenyReadOutsideNat"
    effect    = "Deny"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = ["*"]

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
      values   = [var.terraform_role_arn]
    }
  }
}

module "orders_api_secret" {
  source = "../../../../modules/secrets-manager"

  secret_name             = "acme/homologacao/orders-api"
  description             = "Configuracoes sensiveis do orders-api em homologacao"
  recovery_window_in_days = var.recovery_window_in_days

  # Sem versao inicial: nenhum valor e gravado pelo Terraform.
  create_initial_version = false

  # Resource policy: administradores SSO (AWSReservedSSO_AdministratorAccess_*)
  # gerenciam e leem; a role do Terraform so gerencia (sem GetSecretValue); o
  # orders-api le pela IRSA (stack eks) e pela role EC2 (global/iam). Os ARNs
  # vao em condicao (aws:PrincipalArn), entao a policy nao depende de as roles
  # ja existirem.
  management_policy = true
  secrets_eks       = false
  readonly_principal_patterns = [
    "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/acme-homologacao-orders-api-irsa",
    "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/acme-homologacao-orders-api",
  ]
  additional_policy_json = data.aws_iam_policy_document.network_perimeter.json

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
