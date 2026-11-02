# Topico de eventos de pedidos criado na stack sns. Aplique a stack sns antes desta.
data "terraform_remote_state" "sns" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-222222222222"
    key    = "environments/homologacao/sa-east-1/sns/terraform.tfstate"
    region = "sa-east-1"
  }
}

# Fila de trabalho do payments-worker com DLQ, inscrita no topico de eventos
# de pedidos. O modulo cria a DLQ, a redrive policy, a assinatura SNS e a
# policy da fila (propria conta mais permissao de envio para o topico).
module "payments_worker_queue" {
  source = "../../../../modules/sqs"

  app_name            = "payments-worker"
  app_local           = var.environment
  queue_name_override = "acme-homologacao-payments-worker"

  fifo                       = false
  visibility_timeout_seconds = var.visibility_timeout_seconds
  enable_dlq                 = true

  sns_subscription_topic_arns = [data.terraform_remote_state.sns.outputs.sns_topic_arn]
  sns_raw_message_delivery    = true

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "payments-worker"
  finops_workload    = "payments"
  finops_cost_center = var.finops_cost_center
}
