output "vpc_id" {
  description = "ID da VPC do ambiente."
  value       = module.vpc.vpc_id
}

output "vpc_cidr" {
  description = "CIDR da VPC."
  value       = module.vpc.vpc_cidr
}

output "app_subnet_ids" {
  description = "Subnets da camada app (EKS, EC2, Lambda)."
  value       = module.vpc.app_subnet_ids
}

output "app_subnet_cidrs" {
  description = "CIDRs da camada app, para liberar acesso nos security groups da camada data."
  value       = module.vpc.app_subnet_cidrs
}

output "data_subnet_ids" {
  description = "Subnets da camada data (RDS, ElastiCache)."
  value       = module.vpc.data_subnet_ids
}

output "private_subnet_ids" {
  description = "Alias da camada app (compatibilidade)."
  value       = module.vpc.private_subnet_ids
}

output "app_route_table_ids" {
  description = "Tabelas de rota da camada app."
  value       = module.vpc.app_route_table_ids
}

output "endpoints_security_group_id" {
  description = "Security group dos VPC endpoints de interface."
  value       = module.vpc.endpoints_security_group_id
}

output "interface_endpoint_ids" {
  description = "VPC endpoints de interface, por serviço."
  value       = module.vpc.interface_endpoint_ids
}

output "gateway_endpoint_ids" {
  description = "VPC endpoints de gateway (s3 e dynamodb)."
  value       = module.vpc.gateway_endpoint_ids
}

output "all_endpoint_ids" {
  description = "Todos os VPC endpoints, para condições aws:SourceVpce em policies."
  value       = module.vpc.all_endpoint_ids
}

output "internal_zone_id" {
  description = "Zona DNS privada do ambiente."
  value       = aws_route53_zone.internal.zone_id
}

output "internal_zone_name" {
  description = "Nome da zona DNS privada."
  value       = aws_route53_zone.internal.name
}

output "shared_peering_connection_id" {
  description = "Peering com a rede compartilhada (a conta dona precisa aceitar)."
  value       = module.vpc.peering_connection_id
}

output "public_subnet_ids" {
  description = "Subnets públicas, usadas somente pelo NAT Gateway."
  value       = module.vpc.public_subnet_ids
}

output "nat_public_ip" {
  description = "IP público fixo de saída do ambiente (para liberar em parceiros)."
  value       = module.vpc.nat_public_ip
}
