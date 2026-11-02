output "instance_id" {
  description = "ID da instancia (use com aws ssm start-session)."
  value       = module.ops_runner.instance_id
}

output "instance_private_ip" {
  description = "IP privado da instancia."
  value       = module.ops_runner.instance_private_ip
}

output "security_group_id" {
  description = "Security group criado pelo modulo."
  value       = module.ops_runner.security_group_id
}
