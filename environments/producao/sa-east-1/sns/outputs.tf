output "sns_topic_arn" {
  description = "ARN do topico de eventos de pedidos (consumido pela stack sqs)."
  value       = module.orders_events.topic_arn
}

output "sns_topic_name" {
  description = "Nome do topico de eventos de pedidos."
  value       = module.orders_events.topic_name
}
