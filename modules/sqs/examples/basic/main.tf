provider "aws" {
  region = "sa-east-1"
}

# Gera as filas acme-producao-payments-worker e acme-producao-payments-worker_dlq.
# Sem queue_name_override, o nome seria <app_name>-<app_local> (payments-worker-producao).
module "payments_worker_queue" {
  source = "../../"

  app_name            = "payments-worker"
  app_local           = "producao"
  queue_name_override = "acme-producao-payments-worker"

  fifo                       = false
  visibility_timeout_seconds = 60
  enable_dlq                 = true
  max_receive_count          = 5

  # Assina a fila no tópico de eventos de pedidos
  sns_subscription_topic_arns = [
    "arn:aws:sns:sa-east-1:111111111111:acme-producao-orders-api-events",
  ]
  sns_raw_message_delivery = true

  finops_owner   = "payments-team"
  finops_service = "payments-worker"
}

output "queue_url" {
  value = module.payments_worker_queue.queue_url
}
