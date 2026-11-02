output "endpoint" {
  description = "Endpoint de conexão (host:porta)."
  value       = aws_db_instance.this.endpoint
}

output "address" {
  description = "Hostname da instância, sem a porta (use em registros DNS)."
  value       = aws_db_instance.this.address
}

output "port" {
  description = "Porta do banco."
  value       = aws_db_instance.this.port
}

output "db_name" {
  description = "Nome do banco."
  value       = aws_db_instance.this.db_name
}

output "username" {
  description = "Usuário master."
  value       = aws_db_instance.this.username
}

output "arn" {
  description = "ARN da instância."
  value       = aws_db_instance.this.arn
}

output "identifier" {
  description = "Identificador da instância."
  value       = aws_db_instance.this.identifier
}

output "db_instance_id" {
  description = "ID da instância."
  value       = aws_db_instance.this.id
}

output "master_user_secret_arn" {
  description = "ARN do segredo do Secrets Manager com a senha master, criado e rotacionado pelo RDS (manage_master_user_password)."
  value       = try(aws_db_instance.this.master_user_secret[0].secret_arn, null)
}

output "security_group_id" {
  description = "ID do security group da instância."
  value       = aws_security_group.this.id
}

output "subnet_group_id" {
  description = "ID do DB subnet group."
  value       = aws_db_subnet_group.this.id
}

output "parameter_group_name" {
  description = "Nome do parameter group criado pelo módulo."
  value       = aws_db_parameter_group.this.name
}

output "cloudwatch_alarms_enabled" {
  description = "Indica se os alarmes do CloudWatch foram criados."
  value       = local.create_alarms
}

output "cpu_alarm_name" {
  description = "Nome do alarme de CPU (null se não criado)."
  value       = try(aws_cloudwatch_metric_alarm.cpu_alarm[0].alarm_name, null)
}

output "storage_critical_alarm_name" {
  description = "Nome do alarme crítico de storage (null se não criado)."
  value       = try(aws_cloudwatch_metric_alarm.storage_critical[0].alarm_name, null)
}

output "storage_warning_alarm_name" {
  description = "Nome do alarme de aviso de storage (null se não criado)."
  value       = try(aws_cloudwatch_metric_alarm.storage_warning[0].alarm_name, null)
}
