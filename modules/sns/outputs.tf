output "topic_arn" {
  description = "ARN do tópico SNS."
  value       = aws_sns_topic.topic.arn
}

output "topic_name" {
  description = "Nome do tópico SNS."
  value       = aws_sns_topic.topic.name
}

output "topic_id" {
  description = "ID do tópico SNS."
  value       = aws_sns_topic.topic.id
}
