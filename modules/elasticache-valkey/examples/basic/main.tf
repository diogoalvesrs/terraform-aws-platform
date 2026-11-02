provider "aws" {
  region = "sa-east-1"
}

resource "random_password" "valkey_auth" {
  length  = 32
  special = false
}

module "valkey" {
  source = "../../"

  valkey_name         = "acme-homologacao-orders-api-cache"
  valkey_node_type    = "cache.t4g.micro"
  valkey_subnet_group = "acme-homologacao-cache-subnets"
  vpc_id              = "vpc-0a1b2c3d4e5f60000"
  allowed_cidr_blocks = ["10.20.0.0/16"]
  environment         = "homologacao"

  # Criptografia em repouso e TLS ficam ligados por padrão
  auth_token = random_password.valkey_auth.result

  finops_service  = "orders-api"
  finops_workload = "orders-api-cache"

  # Em homologação os alarmes não são criados, a menos que sejam forçados
  cloudwatch_alarm_enabled = true
  sns_topic_arn            = "arn:aws:sns:sa-east-1:222222222222:acme-homologacao-alerts"
}

output "valkey_endpoint" {
  value = module.valkey.valkey_endpoint
}
