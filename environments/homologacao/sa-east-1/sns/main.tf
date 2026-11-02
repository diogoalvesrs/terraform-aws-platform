# Topico de eventos de pedidos (fan-out). O orders-api publica e os
# consumidores assinam com filas SQS; a fila do payments-worker (stack sqs)
# e um exemplo. Os alertas de infraestrutura usam o topico da stack monitoring.
module "orders_events" {
  source = "../../../../modules/sns"

  topic_name = "acme-homologacao-orders-events"
  app_name   = "orders-events"
  app_local  = var.environment

  # Standard: entrega at-least-once, sem ordenacao garantida.
  fifo = false

  # SSE com a chave gerenciada da AWS (padrao do modulo).
  kms_master_key_id = "alias/aws/sns"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
