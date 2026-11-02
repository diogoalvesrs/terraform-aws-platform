# Relação com a VPC: nenhum recurso daqui roda na VPC. CloudWatch e EventBridge
# publicam no tópico de alertas como serviços da AWS.
# Alarme de rejeições dos flow logs: não criado de propósito. Os flow logs vão
# para o S3 em Parquet (FinOps), que não gera métrica no CloudWatch; a análise
# é feita com Athena. Para alerta em tempo real, use flow_logs_destination =
# "cloud-watch-logs" na stack network e crie aqui um metric filter de REJECT
# (custo de ingestão no CloudWatch Logs).

data "aws_caller_identity" "current" {}

locals {
  name       = "acme-${var.environment}"
  account_id = data.aws_caller_identity.current.account_id
}

################################################################################
# Tópico de alertas (criptografado com chave própria)
################################################################################

# Chave gerenciada pelo cliente: a chave padrão aws/sns não deixa o
# CloudWatch e o EventBridge publicarem no tópico.
resource "aws_kms_key" "alerts" {
  description             = "Criptografia do topico de alertas de ${var.environment}"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AdministracaoPelaConta"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${local.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      # Uso da chave restrito a alarmes e regras desta conta (evita o
      # "confused deputy": outro cliente usando o servico para chegar aqui).
      {
        Sid       = "PublicacaoPeloCloudWatch"
        Effect    = "Allow"
        Principal = { Service = "cloudwatch.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey*"]
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account_id }
          ArnLike      = { "aws:SourceArn" = "arn:aws:cloudwatch:*:${local.account_id}:alarm:*" }
        }
      },
      {
        Sid       = "PublicacaoPeloEventBridge"
        Effect    = "Allow"
        Principal = { Service = "events.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey*"]
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account_id }
          ArnLike      = { "aws:SourceArn" = "arn:aws:events:*:${local.account_id}:rule/${local.name}-*" }
        }
      }
    ]
  })
}

resource "aws_kms_alias" "alerts" {
  name          = "alias/${local.name}-alerts"
  target_key_id = aws_kms_key.alerts.key_id
}

resource "aws_sns_topic" "alerts" {
  name              = "${local.name}-alerts"
  kms_master_key_id = aws_kms_key.alerts.arn
}

resource "aws_sns_topic_policy" "alerts" {
  arn = aws_sns_topic.alerts.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "PublicacaoPelosServicos"
        Effect = "Allow"
        Principal = {
          Service = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
        }
        Action   = "sns:Publish"
        Resource = aws_sns_topic.alerts.arn
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account_id }
        }
      }
    ]
  })
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Alarmes do RDS (CPU, storage, memoria, conexoes) ficam no modulo rds, na
# stack rds, para nao duplicar o alarme de CPU aqui.

################################################################################
# Log group da aplicação
################################################################################

resource "aws_cloudwatch_log_group" "orders_api" {
  name              = "/acme/${var.environment}/orders-api"
  retention_in_days = var.log_retention_days

  tags = {
    Service = "orders-api"
  }
}

################################################################################
# Regra EventBridge: achados do GuardDuty com severidade alta
################################################################################

resource "aws_cloudwatch_event_rule" "guardduty_high" {
  name        = "${local.name}-guardduty-severidade-alta"
  description = "Encaminha achados do GuardDuty com severidade 7 ou mais para o topico de alertas"

  event_pattern = jsonencode({
    source        = ["aws.guardduty"]
    "detail-type" = ["GuardDuty Finding"]
    detail = {
      severity = [{ numeric = [">=", 7] }]
    }
  })
}

resource "aws_cloudwatch_event_target" "guardduty_high_to_sns" {
  rule      = aws_cloudwatch_event_rule.guardduty_high.name
  target_id = "sns-alerts"
  arn       = aws_sns_topic.alerts.arn

  # Mensagem curta e legível no e-mail, em vez do JSON inteiro.
  input_transformer {
    input_paths = {
      severity = "$.detail.severity"
      type     = "$.detail.type"
      account  = "$.account"
      region   = "$.region"
    }
    input_template = "\"GuardDuty: <type> (severidade <severity>) na conta <account>, regiao <region>.\""
  }
}
