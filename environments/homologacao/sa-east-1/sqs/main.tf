# Topico de eventos de pedidos criado na stack sns. Aplique a stack sns antes desta.
data "terraform_remote_state" "sns" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-222222222222"
    key    = "environments/homologacao/sa-east-1/sns/terraform.tfstate"
    region = "sa-east-1"
  }
}

data "aws_caller_identity" "current" {}

# Perímetro de rede da fila. Não há endpoint de interface de SQS na VPC (custo
# por hora e por zona): o tráfego da camada app sai pelo NAT Gateway da VPC,
# por isso a condição usa aws:SourceVpc e não aws:SourceVpce.
# A AWS só preenche aws:SourceVpc quando a chamada passa por um VPC endpoint;
# negar quando a chave falta bloquearia a própria camada app. Então:
#   * DenyOtherVpcs: nega chamadas que chegam por endpoint de outra VPC
#     (chave presente e diferente). Se a rede compartilhada centralizar um
#     endpoint de SQS, inclua a VPC dela em allowed_source_vpc_ids.
#   * DenyOutsideAccount: nega principals de fora da conta, exceto o SNS, que
#     entrega na fila as mensagens do tópico de eventos.
# A role do Terraform é da própria conta e fica de fora dos dois.
locals {
  allowed_source_vpc_ids = [data.terraform_remote_state.network.outputs.vpc_id]

  network_perimeter_statements = [
    {
      Sid       = "DenyOtherVpcs"
      Effect    = "Deny"
      Principal = "*"
      Action    = "SQS:*"
      Condition = {
        Null            = { "aws:SourceVpc" = "false" }
        StringNotEquals = { "aws:SourceVpc" = local.allowed_source_vpc_ids }
        ArnNotEquals    = { "aws:PrincipalArn" = var.terraform_role_arn }
      }
    },
    {
      Sid       = "DenyOutsideAccount"
      Effect    = "Deny"
      Principal = "*"
      Action    = "SQS:*"
      Condition = {
        StringNotEquals         = { "aws:PrincipalAccount" = data.aws_caller_identity.current.account_id }
        StringNotEqualsIfExists = { "aws:PrincipalServiceName" = ["sns.amazonaws.com"] }
      }
    },
  ]
}

# Fila de trabalho do payments-worker com DLQ, inscrita no topico de eventos
# de pedidos. O modulo cria a DLQ, a redrive policy (da fila e da assinatura
# SNS), a assinatura SNS, os alarmes e as policies das filas (propria conta,
# permissao de envio para o topico e Deny sem TLS).
module "payments_worker_queue" {
  source = "../../../../modules/sqs"

  app_name            = "payments-worker"
  app_local           = var.environment
  queue_name_override = "acme-homologacao-payments-worker"

  fifo                       = false
  visibility_timeout_seconds = var.visibility_timeout_seconds
  enable_dlq                 = true

  # Fila principal guarda 4 dias; a DLQ guarda 14 para dar tempo de investigar.
  message_retention_seconds     = 345600
  dlq_message_retention_seconds = 1209600

  sns_subscription_topic_arns = [data.terraform_remote_state.sns.outputs.sns_topic_arn]
  sns_raw_message_delivery    = true

  additional_policy_statements = local.network_perimeter_statements

  # Alarmes: DLQ com mensagens e mensagem mais antiga da fila acima de 1 hora.
  alarm_sns_topic_arn                  = data.terraform_remote_state.monitoring.outputs.alerts_topic_arn
  oldest_message_age_threshold_seconds = 3600

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "payments-worker"
  finops_workload    = "payments"
  finops_cost_center = var.finops_cost_center
}
