output "instance_id" {
  description = "ID da instância."
  value       = aws_instance.this.id
}

output "instance_arn" {
  description = "ARN da instância."
  value       = aws_instance.this.arn
}

output "instance_private_ip" {
  description = "IP privado da instância."
  value       = aws_instance.this.private_ip
}

output "instance_public_ip" {
  description = "IP público da instância (vazio se não houver)."
  value       = aws_instance.this.public_ip
}

output "instance_private_dns" {
  description = "DNS privado da instância."
  value       = aws_instance.this.private_dns
}

output "instance_public_dns" {
  description = "DNS público da instância (vazio se não houver)."
  value       = aws_instance.this.public_dns
}

output "primary_network_interface_id" {
  description = "ENI primária da instância."
  value       = aws_instance.this.primary_network_interface_id
}

output "security_group_id" {
  description = "ID do security group criado."
  value       = aws_security_group.this.id
}

output "security_group_name" {
  description = "Nome do security group criado."
  value       = aws_security_group.this.name
}
