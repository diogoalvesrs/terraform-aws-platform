# Cache Valkey do orders-api, em subnets privadas, com criptografia em repouso
# e em transito e alarmes basicos enviados ao topico de alertas.
resource "aws_elasticache_subnet_group" "this" {
  name        = "acme-homologacao-orders-api-cache"
  description = "Subnets privadas do cache do orders-api"
  subnet_ids  = data.terraform_remote_state.network.outputs.private_subnet_ids
}

module "orders_api_cache" {
  source = "../../../../modules/elasticache-valkey"

  valkey_name           = "acme-homologacao-orders-api"
  valkey_engine_version = "8.0"
  valkey_node_type      = var.node_type
  num_cache_nodes       = var.num_cache_nodes
  multi_az_enabled      = var.multi_az_enabled
  valkey_subnet_group   = aws_elasticache_subnet_group.this.name

  at_rest_encryption_enabled = true
  transit_encryption_enabled = true

  vpc_id              = data.terraform_remote_state.network.outputs.vpc_id
  allowed_cidr_blocks = [data.terraform_remote_state.network.outputs.vpc_cidr]
  environment         = var.environment

  cloudwatch_alarm_enabled = true
  sns_topic_arn            = data.terraform_remote_state.monitoring.outputs.alerts_topic_arn

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
