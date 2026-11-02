output "alerts_topic_arn" {
  description = "ARN do tópico de alertas (use em alarm_actions de outras stacks)."
  value       = aws_sns_topic.alerts.arn
}

output "alerts_kms_key_arn" {
  description = "ARN da chave KMS do tópico de alertas."
  value       = aws_kms_key.alerts.arn
}

output "orders_api_log_group_name" {
  description = "Nome do log group da orders-api."
  value       = aws_cloudwatch_log_group.orders_api.name
}

output "rds_cpu_alarm_arn" {
  description = "ARN do alarme de CPU do RDS."
  value       = aws_cloudwatch_metric_alarm.rds_cpu_high.arn
}

output "guardduty_rule_arn" {
  description = "ARN da regra EventBridge do GuardDuty."
  value       = aws_cloudwatch_event_rule.guardduty_high.arn
}
