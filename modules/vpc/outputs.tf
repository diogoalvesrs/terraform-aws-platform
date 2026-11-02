output "vpc_id" {
  description = "ID da VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "CIDR da VPC."
  value       = aws_vpc.this.cidr_block
}

output "availability_zones" {
  description = "Zonas usadas pelas subnets."
  value       = var.availability_zones
}

output "app_subnet_ids" {
  description = "Subnets da camada app (EKS, EC2, Lambda)."
  value       = aws_subnet.app[*].id
}

output "app_subnet_cidrs" {
  description = "CIDRs da camada app. Use para liberar acesso nos security groups da camada data."
  value       = aws_subnet.app[*].cidr_block
}

output "data_subnet_ids" {
  description = "Subnets da camada data (RDS, ElastiCache)."
  value       = aws_subnet.data[*].id
}

output "data_subnet_cidrs" {
  description = "CIDRs da camada data."
  value       = aws_subnet.data[*].cidr_block
}

output "private_subnet_ids" {
  description = "Alias de app_subnet_ids, para compatibilidade com stacks que esperam esse nome."
  value       = aws_subnet.app[*].id
}

output "public_subnet_ids" {
  description = "Subnets públicas, usadas somente pelo NAT Gateway (vazio se o NAT estiver desligado)."
  value       = aws_subnet.public[*].id
}

output "nat_public_ip" {
  description = "IP público fixo de saída (útil para liberar a plataforma em parceiros). Vazio se o NAT estiver desligado."
  value       = try(aws_eip.nat[0].public_ip, "")
}

output "app_route_table_ids" {
  description = "Tabelas de rota da camada app."
  value       = aws_route_table.app[*].id
}

output "data_route_table_id" {
  description = "Tabela de rota da camada data."
  value       = aws_route_table.data.id
}

output "endpoints_security_group_id" {
  description = "Security group dos VPC endpoints de interface."
  value       = aws_security_group.endpoints.id
}

output "interface_endpoint_ids" {
  description = "IDs dos VPC endpoints de interface, por serviço (ex.: ecr.api, ecr.dkr, sts). Vazio quando nenhum é criado."
  value       = { for k, v in aws_vpc_endpoint.interface : k => v.id }
}

output "gateway_endpoint_ids" {
  description = "IDs dos VPC endpoints de gateway (s3 e dynamodb)."
  value       = { for k, v in aws_vpc_endpoint.gateway : k => v.id }
}

output "all_endpoint_ids" {
  description = "Todos os endpoints (interface e gateway). Útil em condições aws:SourceVpce."
  value       = concat([for v in aws_vpc_endpoint.interface : v.id], [for v in aws_vpc_endpoint.gateway : v.id])
}

output "flow_logs_destination_arn" {
  description = "Bucket S3 ou log group que recebe os flow logs."
  value       = local.flow_logs_to_s3 ? aws_s3_bucket.flow_logs[0].arn : aws_cloudwatch_log_group.flow_logs[0].arn
}

output "peering_connection_id" {
  description = "ID do peering com a rede compartilhada (vazio se não houver)."
  value       = try(aws_vpc_peering_connection.shared[0].id, "")
}
