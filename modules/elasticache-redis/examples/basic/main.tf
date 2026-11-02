provider "aws" {
  region = "sa-east-1"
}

module "orders_cache" {
  source = "../../"

  redis_name          = "acme-producao-orders-cache"
  redis_node_type     = "cache.t4g.small"
  redis_subnet_group  = "acme-producao-cache-subnets"
  vpc_id              = "vpc-0a1b2c3d4e5f67890"
  allowed_cidr_blocks = ["10.10.0.0/16"]
  environment         = "producao"
  finops_owner        = "payments-team"

  additional_ingress_rules = [
    {
      cidr_blocks = ["10.0.0.0/16"]
      description = "Acesso a partir da rede compartilhada (VPN)"
    }
  ]

  snapshot_retention_limit = 3

  # Em produção os alarmes ligam sozinhos quando há tópico SNS.
  sns_topic_arn                 = "arn:aws:sns:sa-east-1:111111111111:acme-producao-alarms"
  current_connections_threshold = 200
}

output "redis_endpoint" {
  value = module.orders_cache.redis_endpoint
}
