# Rede do ambiente: VPC com as cargas em subnets privadas, NAT Gateway único e zona DNS privada.
# As outras stacks leem estas saídas por terraform_remote_state (ver data.tf delas).

module "vpc" {
  source = "../../../../modules/vpc"

  name               = "acme-${var.environment}"
  environment        = var.environment
  cidr_block         = var.vpc_cidr
  availability_zones = var.availability_zones

  # Endpoints de interface só para ECR (ecr.api e ecr.dkr) e STS, em 2 zonas.
  # Motivo: com o NAT único, se a zona do NAT cair, as outras zonas ainda baixam
  # imagens do ECR (as camadas vêm do S3 pelo endpoint de gateway) e obtêm
  # credenciais IRSA pelo STS, então os pods continuam subindo. O resto
  # (Secrets Manager, CloudWatch Logs, SQS, SNS, API Gateway) sai pelo NAT.
  # S3 e DynamoDB usam endpoints de gateway, gratuitos e sempre ligados.
  interface_endpoints = ["ecr.api", "ecr.dkr", "sts"]
  endpoint_az_count   = var.endpoint_az_count

  # Flow logs de todo o tráfego, 365 dias no S3 (Parquet com ciclo de vida
  # para classes mais baratas, custo baixo mesmo com retenção longa).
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

# Zona privada para nomes internos (ex.: orders-db.internal.example.com).
resource "aws_route53_zone" "internal" {
  name    = var.internal_zone_name
  comment = "Zona privada da VPC acme-${var.environment}"

  vpc {
    vpc_id = module.vpc.vpc_id
  }
}
