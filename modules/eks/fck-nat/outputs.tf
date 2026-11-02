output "ami_id" {
  description = "AMI usada pela instância do fck-nat."
  value       = data.aws_ami.fck_nat.id
}

output "instance_id" {
  description = "ID da instância do fck-nat."
  value       = aws_instance.fck_nat.id
}

output "instance_arn" {
  description = "ARN da instância do fck-nat."
  value       = aws_instance.fck_nat.arn
}

output "network_interface_id" {
  description = "ENI primária, usada como alvo das rotas NAT."
  value       = aws_instance.fck_nat.primary_network_interface_id
}

output "security_group_id" {
  description = "ID do security group do fck-nat."
  value       = aws_security_group.fck_nat.id
}

output "eip_allocation_id" {
  description = "Allocation ID do Elastic IP do fck-nat."
  value       = var.existing_eip_allocation_id == null ? aws_eip.fck_nat[0].allocation_id : var.existing_eip_allocation_id
}

output "eip_public_ip" {
  description = "IP público de saída do fck-nat."
  value       = var.existing_eip_allocation_id == null ? aws_eip.fck_nat[0].public_ip : aws_eip_association.existing[0].public_ip
}

output "route_ids" {
  description = "IDs das rotas default criadas pelo módulo."
  value       = aws_route.fck_nat[*].id
}
