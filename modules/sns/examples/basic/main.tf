provider "aws" {
  region = "sa-east-1"
}

module "order_events_topic" {
  source = "../../"

  topic_name = "acme-producao-orders-api-events"
  app_name   = "orders-api"
  app_local  = "producao"

  # Standard (padrão): entrega ao menos uma vez, sem ordem garantida
  fifo = false

  # Criptografia em repouso com a chave gerenciada da AWS (padrão)
  kms_master_key_id = "alias/aws/sns"

  publisher_role_arns = [
    "arn:aws:iam::111111111111:role/orders-api-role-producao",
  ]
}

output "topic_arn" {
  value = module.order_events_topic.topic_arn
}
