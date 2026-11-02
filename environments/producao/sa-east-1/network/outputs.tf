output "vpc_id" {
  description = "ID da VPC do ambiente."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "CIDR da VPC."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "IDs das subnets públicas."
  value       = [for s in aws_subnet.public : s.id]
}

output "private_subnet_ids" {
  description = "IDs das subnets privadas."
  value       = [for s in aws_subnet.private : s.id]
}

output "private_route_table_ids" {
  description = "IDs das tabelas de rota privadas."
  value       = [for rt in aws_route_table.private : rt.id]
}

output "nat_public_ips" {
  description = "IPs públicos dos NAT Gateways (úteis para liberar em parceiros)."
  value       = [for e in aws_eip.nat : e.public_ip]
}

output "shared_peering_connection_id" {
  description = "ID do peering com a rede compartilhada (a conta dona precisa aceitar)."
  value       = aws_vpc_peering_connection.shared.id
}

output "orders_api_security_group_id" {
  description = "ID do security group de exemplo da orders-api."
  value       = aws_security_group.orders_api.id
}
