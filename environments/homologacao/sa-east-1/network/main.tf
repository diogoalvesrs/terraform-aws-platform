# Rede do ambiente: VPC com as cargas em subnets privadas, NAT Gateway único e zona DNS privada.
# As outras stacks leem estas saídas por terraform_remote_state (ver data.tf delas).

module "vpc" {
  source = "../../../../modules/vpc"

  name               = "acme-${var.environment}"
  environment        = var.environment
  cidr_block         = var.vpc_cidr
  availability_zones = var.availability_zones

  # Homologação no mínimo: nenhum endpoint de interface. ECR, STS, Secrets
  # Manager, CloudWatch Logs e o resto saem pelo NAT único. S3 e DynamoDB
  # usam endpoints de gateway, gratuitos e sempre ligados.
  interface_endpoints = []

  # Flow logs só do tráfego rejeitado, 30 dias no S3.
  flow_logs_traffic_type   = var.flow_logs_traffic_type
  flow_logs_retention_days = var.flow_logs_retention_days

  # Saída para a internet: um NAT Gateway único para todas as zonas (FinOps).
  enable_nat_gateway = true

  # Tag de descoberta do Karpenter só nas subnets app: o EC2NodeClass escolhe
  # as subnets dos nós por karpenter.sh/discovery = nome do cluster, então os
  # nós nunca caem na camada data nem na subnet pública do NAT.
  app_subnet_tags = {
    "karpenter.sh/discovery" = var.eks_cluster_name
  }

  # Acesso à rede compartilhada.
  organization_id = var.organization_id
  peering = {
    peer_vpc_id   = var.shared_vpc_id
    peer_owner_id = var.shared_vpc_owner_id
    peer_cidr     = var.shared_vpc_cidr
  }
}

# Zona privada para nomes internos (ex.: orders-db.internal.hml.example.com).
resource "aws_route53_zone" "internal" {
  name    = var.internal_zone_name
  comment = "Zona privada da VPC acme-${var.environment}"

  vpc {
    vpc_id = module.vpc.vpc_id
  }
}
