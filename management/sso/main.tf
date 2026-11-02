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
  description      = "Visualizacao de metadados na conta mais Session Manager e consulta de logs"
  instance_arn     = local.instance_arn
  session_duration = var.session_duration
}

# ViewOnlyAccess lista e descreve recursos sem ler dados (objetos do S3, itens do
# DynamoDB, mensagens de fila), ao contrário do ReadOnlyAccess.
resource "aws_ssoadmin_managed_policy_attachment" "platform_operator_viewonly" {
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.platform_operator.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"
}

resource "aws_ssoadmin_permission_set_inline_policy" "platform_operator" {
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.platform_operator.arn

  inline_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Sessão só em instâncias com a tag Environment de um ambiente gerenciado.
        Sid      = "SessionManagerInstanciasDoAmbiente"
        Effect   = "Allow"
        Action   = ["ssm:StartSession"]
        Resource = "arn:aws:ec2:*:*:instance/*"
        Condition = {
          StringEquals = { "ssm:resourceTag/Environment" = var.ssm_session_environments }
        }
      },
      {
        # Só o documento de sessão padrão, que carrega as preferências do Session
        # Manager (com o log das sessões). SessionDocumentAccessCheck impede abrir
        # sessão com outro documento, como port forwarding sem log.
        Sid      = "SessionManagerDocumentoComLog"
        Effect   = "Allow"
        Action   = ["ssm:StartSession"]
        Resource = "arn:aws:ssm:*:*:document/${var.ssm_session_document_name}"
        Condition = {
          BoolIfExists = { "ssm:SessionDocumentAccessCheck" = "true" }
        }
      },
      {
        # Encerrar ou retomar apenas as próprias sessões.
        Sid      = "SessionManagerProprias"
        Effect   = "Allow"
        Action   = ["ssm:TerminateSession", "ssm:ResumeSession"]
        Resource = "arn:aws:ssm:*:*:session/$${aws:userid}-*"
      },
      {
        Sid      = "ConsultarLogs"
        Effect   = "Allow"
        Action   = ["logs:StartQuery", "logs:StopQuery", "logs:GetQueryResults"]
        Resource = "*"
      },
      {
        # ViewOnlyAccess não abre valores de segredo; o Deny deixa isso explícito.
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
    aws_ssoadmin_managed_policy_attachment.platform_operator_viewonly,
    aws_ssoadmin_permission_set_inline_policy.platform_operator,
  ]
}
