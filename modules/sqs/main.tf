data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

locals {
  fifo_str   = var.fifo ? ".fifo" : "" # Filas FIFO exigem o sufixo .fifo no nome
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.name

  queue_name     = var.queue_name_override != null ? var.queue_name_override : "${var.app_name}-${var.app_local}${local.fifo_str}"
  queue_dlq_name = var.queue_name_override != null ? "${trimsuffix(var.queue_name_override, local.fifo_str)}_dlq${local.fifo_str}" : "${var.app_name}-${var.app_local}-dlq${local.fifo_str}"

  queue_arn     = "arn:aws:sqs:${local.region}:${local.account_id}:${local.queue_name}"
  queue_dlq_arn = "arn:aws:sqs:${local.region}:${local.account_id}:${local.queue_dlq_name}"

  # Conta atual + contas adicionais com acesso à fila
  all_aws_accounts = concat(
    ["arn:aws:iam::${local.account_id}:root"],
    [for account in var.additional_aws_accounts : "arn:aws:iam::${account}:root"]
  )

  additional_principal_statements = length(var.additional_principal_arns) > 0 ? [
    {
      Sid       = "AllowAdditionalPrincipals"
      Effect    = "Allow"
      Principal = { AWS = var.additional_principal_arns }
      Action    = var.additional_principal_actions
      Resource  = local.queue_arn
    }
  ] : []

  additional_principal_statements_dlq = length(var.additional_principal_arns) > 0 ? [
    {
      Sid       = "AllowAdditionalPrincipals"
      Effect    = "Allow"
      Principal = { AWS = var.additional_principal_arns }
      Action    = var.additional_principal_actions
      Resource  = local.queue_dlq_arn
    }
  ] : []

  # Statements extras da stack, com o Resource de cada fila preenchido aqui.
  extra_statements     = [for s in var.additional_policy_statements : merge(s, { Resource = local.queue_arn })]
  extra_statements_dlq = [for s in var.additional_policy_statements : merge(s, { Resource = local.queue_dlq_arn })]

  # Nega qualquer chamada sem TLS (aws:SecureTransport = false) na fila e na DLQ.
  deny_insecure_transport = [
    {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "SQS:*"
      Resource  = local.queue_arn
      Condition = {
        Bool = { "aws:SecureTransport" = "false" }
      }
    }
  ]
  deny_insecure_transport_dlq = [for s in local.deny_insecure_transport : merge(s, { Resource = local.queue_dlq_arn })]

  # Permite que os tópicos SNS informados publiquem na fila.
  # Fica vazio quando não há assinaturas, mantendo a policy original.
  sns_publish_statements = length(var.sns_subscription_topic_arns) > 0 ? [
    {
      Sid       = "AllowSNSPublish"
      Effect    = "Allow"
      Principal = { Service = "sns.amazonaws.com" }
      Action    = "SQS:SendMessage"
      Resource  = local.queue_arn
      Condition = {
        ArnEquals = { "aws:SourceArn" = var.sns_subscription_topic_arns }
      }
    }
  ] : []

  # A DLQ também recebe do SNS: é o destino das entregas que o SNS não
  # conseguiu fazer na fila (redrive_policy da assinatura).
  sns_publish_statements_dlq = [for s in local.sns_publish_statements : merge(s, { Resource = local.queue_dlq_arn })]

  create_alarms = var.alarm_sns_topic_arn != ""
  alarm_actions = [var.alarm_sns_topic_arn]
}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner != null ? var.finops_owner : ""
  finops_env         = var.finops_env != null ? var.finops_env : ""
  raw_environment    = var.app_local
  finops_service     = var.finops_service != null ? var.finops_service : ""
  finops_workload    = var.finops_workload != null ? var.finops_workload : ""
  finops_cost_center = var.finops_cost_center != null ? var.finops_cost_center : ""
  identifier         = var.app_name
}

################################################################################
# Dead-letter queue
################################################################################

resource "aws_sqs_queue" "queue_dlq" {
  name                              = local.queue_dlq_name
  fifo_queue                        = var.fifo
  content_based_deduplication       = var.fifo ? var.content_based_deduplication : false
  deduplication_scope               = var.fifo && var.high_throughput ? "messageGroup" : null
  fifo_throughput_limit             = var.fifo && var.high_throughput ? "perMessageGroupId" : null
  delay_seconds                     = 0
  max_message_size                  = var.max_message_size
  message_retention_seconds         = var.dlq_message_retention_seconds # 14 dias por padrão (o máximo): tempo para investigar falhas
  receive_wait_time_seconds         = 0
  visibility_timeout_seconds        = var.visibility_timeout_seconds
  sqs_managed_sse_enabled           = true
  kms_data_key_reuse_period_seconds = 300

  policy = jsonencode({
    Version = "2012-10-17"
    Id      = "__default_policy_ID"
    Statement = concat([
      {
        Sid       = "__owner_statement"
        Effect    = "Allow"
        Principal = { AWS = local.all_aws_accounts }
        Action    = "SQS:*"
        Resource  = local.queue_dlq_arn
      }
    ], local.deny_insecure_transport_dlq, local.additional_principal_statements_dlq, local.sns_publish_statements_dlq, local.extra_statements_dlq)
  })

  tags = merge(
    { Name = local.queue_dlq_name },
    module.finops_tags.tags,
    var.tags
  )
}

################################################################################
# Fila principal
################################################################################

resource "aws_sqs_queue" "queue" {
  name                              = local.queue_name
  fifo_queue                        = var.fifo
  content_based_deduplication       = var.fifo ? var.content_based_deduplication : false
  deduplication_scope               = var.fifo && var.high_throughput ? "messageGroup" : null
  fifo_throughput_limit             = var.fifo && var.high_throughput ? "perMessageGroupId" : null
  delay_seconds                     = 0
  max_message_size                  = var.max_message_size
  message_retention_seconds         = var.message_retention_seconds
  receive_wait_time_seconds         = 20 # Long polling: menos chamadas vazias e menor custo
  visibility_timeout_seconds        = var.visibility_timeout_seconds
  sqs_managed_sse_enabled           = true
  kms_data_key_reuse_period_seconds = 300

  redrive_policy = var.enable_dlq ? jsonencode({
    deadLetterTargetArn = aws_sqs_queue.queue_dlq.arn
    maxReceiveCount     = var.max_receive_count
  }) : null

  policy = jsonencode({
    Version = "2012-10-17"
    Id      = "__default_policy_ID"
    Statement = concat([
      {
        Sid       = "__owner_statement"
        Effect    = "Allow"
        Principal = { AWS = local.all_aws_accounts }
        Action    = "SQS:*"
        Resource  = local.queue_arn
      }
    ], local.deny_insecure_transport, local.additional_principal_statements, local.sns_publish_statements, local.extra_statements)
  })

  tags = merge(
    { Name = local.queue_name },
    module.finops_tags.tags,
    var.tags
  )
}

################################################################################
# Integrações opcionais
################################################################################

resource "aws_lambda_event_source_mapping" "event_source_mapping" {
  count            = var.trigger_lambda != null ? 1 : 0
  event_source_arn = aws_sqs_queue.queue.arn
  enabled          = true
  function_name    = var.trigger_lambda
  batch_size       = 1
}

# Assina a fila nos tópicos SNS informados. O tópico precisa existir antes
# (aplicado no seu próprio diretório/state).
resource "aws_sns_topic_subscription" "queue" {
  for_each = toset(var.sns_subscription_topic_arns)

  topic_arn            = each.value
  protocol             = "sqs"
  endpoint             = aws_sqs_queue.queue.arn
  raw_message_delivery = var.sns_raw_message_delivery

  # Mensagens que o SNS não consegue entregar na fila (fila apagada, policy
  # errada) vão para a DLQ em vez de se perderem.
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.queue_dlq.arn
  })
}

################################################################################
# Alarmes do CloudWatch
################################################################################

# Qualquer mensagem na DLQ é falha de processamento (ou de entrega do SNS).
resource "aws_cloudwatch_metric_alarm" "dlq_messages_visible" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "SQS [${local.queue_dlq_name}] Messages in DLQ"
  alarm_description   = "A DLQ ${local.queue_dlq_name} tem mensagens visiveis. Investigue a falha e reprocesse (redrive) depois da correcao."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"

  dimensions = {
    QueueName = aws_sqs_queue.queue_dlq.name
  }

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []

  tags = merge({ Name = "${local.queue_dlq_name}-messages-visible" }, module.finops_tags.tags, var.tags)
}

# Mensagem mais antiga da fila principal: consumidor parado ou lento.
resource "aws_cloudwatch_metric_alarm" "oldest_message_age" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "SQS [${local.queue_name}] Oldest Message Age High"
  alarm_description   = "A mensagem mais antiga da fila ${local.queue_name} passou de ${var.oldest_message_age_threshold_seconds}s. O consumidor pode estar parado ou sem capacidade."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateAgeOfOldestMessage"
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.oldest_message_age_threshold_seconds
  treat_missing_data  = "notBreaching"

  dimensions = {
    QueueName = aws_sqs_queue.queue.name
  }

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []

  tags = merge({ Name = "${local.queue_name}-oldest-message-age" }, module.finops_tags.tags, var.tags)
}
