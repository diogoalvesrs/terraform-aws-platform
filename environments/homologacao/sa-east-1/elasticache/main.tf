# Cache Valkey do orders-api, na camada data da VPC, com criptografia em repouso
# e em transito. Em homologacao, sem alarmes.
resource "aws_elasticache_subnet_group" "this" {
  name        = "acme-homologacao-orders-api-cache"
  description = "Camada data da VPC (cache do orders-api)"
  subnet_ids  = data.terraform_remote_state.network.outputs.data_subnet_ids
}

module "orders_api_cache" {
  source = "../../../../modules/elasticache-valkey"

  valkey_name           = "acme-homologacao-orders-api"
  valkey_engine_version = "8.0"
  valkey_node_type      = var.node_type
  num_cache_nodes       = var.num_cache_nodes
  multi_az_enabled      = var.multi_az_enabled
  valkey_subnet_group   = aws_elasticache_subnet_group.this.name

  # TLS obrigatorio e AUTH com token gerado aqui e guardado no Secrets Manager.
  at_rest_encryption_enabled = true
  transit_encryption_enabled = true
  transit_encryption_mode    = "required"
  auth_token                 = random_password.valkey_auth.result

  # Snapshots diarios e manutencao semanal (UTC), sem sobrepor as janelas do RDS.
  snapshot_retention_limit = 1
  snapshot_window          = "02:00-03:00"
  maintenance_window       = "tue:03:30-tue:04:30"

  # Só a camada app acessa a porta 6379 (mesmo recorte da NACL da camada data).
  vpc_id              = data.terraform_remote_state.network.outputs.vpc_id
  allowed_cidr_blocks = data.terraform_remote_state.network.outputs.app_subnet_cidrs
  environment         = var.environment

  # Homologacao sem alarmes do cache (padrao do modulo: so em producao).
  cloudwatch_alarm_enabled = false
  sns_topic_arn            = data.terraform_remote_state.monitoring.outputs.alerts_topic_arn

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}

# Nome estável na zona privada do ambiente (ex.: orders-cache.internal.hml.example.com),
# apontando para o endpoint primário (escrita).
resource "aws_route53_record" "orders_cache" {
  zone_id = data.terraform_remote_state.network.outputs.internal_zone_id
  name    = "orders-cache.${data.terraform_remote_state.network.outputs.internal_zone_name}"
  type    = "CNAME"
  ttl     = 60
  records = [module.orders_api_cache.valkey_endpoint]
}

################################################################################
# Token AUTH do Valkey
################################################################################

# O token e gerado pelo Terraform, entra no replication group e e gravado no
# Secrets Manager, de onde a aplicacao le (junto com host e porta). Atencao: o
# valor tambem fica no state desta stack (random_password e o atributo
# auth_token do replication group). O state esta no bucket S3 com criptografia
# e acesso restrito, que e o que protege esse valor.
# Caracteres especiais limitados ao que o ElastiCache aceita (sem / " @).
resource "random_password" "valkey_auth" {
  length           = 32
  special          = true
  override_special = "!#$%&*()-_=+<>?"
}

# Segredo com a chave gerenciada aws/secretsmanager (sem CMK nova).
resource "aws_secretsmanager_secret" "valkey_auth" {
  name                    = "acme/homologacao/orders-api-cache"
  description             = "Token AUTH, host e porta do Valkey do orders-api (homologacao)"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "valkey_auth" {
  secret_id = aws_secretsmanager_secret.valkey_auth.id
  secret_string = jsonencode({
    auth_token = random_password.valkey_auth.result
    host       = module.orders_api_cache.valkey_endpoint
    port       = module.orders_api_cache.valkey_port
    tls        = true
  })
}
