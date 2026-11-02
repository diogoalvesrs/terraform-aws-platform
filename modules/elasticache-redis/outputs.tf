output "redis_endpoint" {
  description = "Endereço DNS do nó Redis."
  value       = aws_elasticache_cluster.redis.cache_nodes[0].address
}

output "redis_port" {
  description = "Porta do Redis."
  value       = aws_elasticache_cluster.redis.cache_nodes[0].port
}

output "redis_security_group_id" {
  description = "ID do security group do cluster."
  value       = aws_security_group.redis_sg.id
}

output "redis_cluster_id" {
  description = "ID do cluster Redis."
  value       = aws_elasticache_cluster.redis.cluster_id
}

output "alarm_arns" {
  description = "ARNs dos alarmes criados (lista vazia quando os alarmes estão desligados)."
  value = concat(
    aws_cloudwatch_metric_alarm.cpu_utilization[*].arn,
    aws_cloudwatch_metric_alarm.memory_usage[*].arn,
    aws_cloudwatch_metric_alarm.current_connections[*].arn,
  )
}
