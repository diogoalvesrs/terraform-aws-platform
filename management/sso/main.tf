data "aws_ssoadmin_instances" "this" {}

locals {
  instance_arn      = tolist(data.aws_ssoadmin_instances.this.arns)[0]
  identity_store_id = tolist(data.aws_ssoadmin_instances.this.identity_store_ids)[0]
}

################################################################################
# Grupo no Identity Store
################################################################################

resource "aws_identitystore_group" "platform_engineers" {
  identity_store_id = local.identity_store_id
  display_name      = "platform-engineers"
  description       = "Engenharia de plataforma (SRE)"
}

################################################################################
# Permission set: leitura geral mais operação do dia a dia
################################################################################

resource "aws_ssoadmin_permission_set" "platform_operator" {
  name             = "PlatformOperator"
  description      = "Leitura em toda a conta mais Session Manager e leitura de logs"
  instance_arn     = local.instance_arn
  session_duration = var.session_duration
}

resource "aws_ssoadmin_managed_policy_attachment" "platform_operator_readonly" {
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.platform_operator.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_ssoadmin_permission_set_inline_policy" "platform_operator" {
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.platform_operator.arn

  inline_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "SessionManager"
        Effect = "Allow"
        Action = [
          "ssm:StartSession",
          "ssm:TerminateSession",
          "ssm:ResumeSession",
        ]
        Resource = "*"
      },
      {
        Sid      = "ConsultarLogs"
        Effect   = "Allow"
        Action   = ["logs:StartQuery", "logs:StopQuery", "logs:GetQueryResults"]
        Resource = "*"
      },
      {
        # ReadOnlyAccess não abre valores de segredo; isso fica explícito.
        Sid      = "NegarValorDeSegredo"
        Effect   = "Deny"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = "*"
      }
    ]
  })
}

################################################################################
# Atribuição do grupo nas contas (producao e homologacao)
################################################################################

resource "aws_ssoadmin_account_assignment" "platform_operator" {
  for_each = var.target_accounts

  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.platform_operator.arn
  principal_id       = aws_identitystore_group.platform_engineers.group_id
  principal_type     = "GROUP"
  target_id          = each.value
  target_type        = "AWS_ACCOUNT"

  # A atribuição só provisiona a role depois que as policies estão no permission set.
  depends_on = [
    aws_ssoadmin_managed_policy_attachment.platform_operator_readonly,
    aws_ssoadmin_permission_set_inline_policy.platform_operator,
  ]
}
