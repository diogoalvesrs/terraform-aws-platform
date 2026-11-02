output "queue_url" {
  description = "URL da fila principal."
  value       = module.payments_worker_queue.queue_url
}

output "queue_arn" {
  description = "ARN da fila principal."
  value       = module.payments_worker_queue.queue_arn
}

output "dlq_arn" {
  description = "ARN da dead letter queue."
  value       = module.payments_worker_queue.queue_dlq_arn
}
