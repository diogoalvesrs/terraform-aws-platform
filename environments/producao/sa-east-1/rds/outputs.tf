output "rds_endpoint" {
  description = "Endpoint de conexao."
  value       = module.orders_db.endpoint
}

output "rds_port" {
  description = "Porta do banco."
  value       = module.orders_db.port
}

output "rds_identifier" {
  description = "Identificador da instancia."
  value       = module.orders_db.identifier
}

output "rds_security_group_id" {
  description = "Security group da instancia."
  value       = module.orders_db.security_group_id
}

# A senha gerada pelo modulo nao e exposta como output da stack.
output "cloudwatch_alarms" {
  description = "Alarmes criados pelo modulo."
  value = {
    enabled          = module.orders_db.cloudwatch_alarms_enabled
    cpu              = module.orders_db.cpu_alarm_name
    storage_critical = module.orders_db.storage_critical_alarm_name
    storage_warning  = module.orders_db.storage_warning_alarm_name
  }
}
