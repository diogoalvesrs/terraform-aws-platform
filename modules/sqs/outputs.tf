output "queue_arn" {
  description = "ARN da fila principal."
  value       = aws_sqs_queue.queue.arn
}

output "queue_url" {
  description = "URL da fila principal."
  value       = aws_sqs_queue.queue.url
}

output "queue_id" {
  description = "ID da fila principal."
  value       = aws_sqs_queue.queue.id
}

output "queue_name" {
  description = "Nome da fila principal."
  value       = aws_sqs_queue.queue.name
}

output "queue_dlq_arn" {
  description = "ARN da DLQ."
  value       = aws_sqs_queue.queue_dlq.arn
}

output "queue_dlq_url" {
  description = "URL da DLQ."
  value       = aws_sqs_queue.queue_dlq.url
}

output "queue_dlq_name" {
  description = "Nome da DLQ."
  value       = aws_sqs_queue.queue_dlq.name
}
