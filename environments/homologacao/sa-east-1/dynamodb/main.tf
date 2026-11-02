# Tabela de tentativas de envio do servico notifications. Itens expiram por
# TTL e a tabela tem PITR e protecao contra exclusao.
module "send_attempts" {
  source = "../../../../modules/dynamodb"

  table_name   = "acme-homologacao-notifications-send-attempts"
  app_local    = var.environment
  billing_mode = "PAY_PER_REQUEST"

  hash_key  = "message_id"
  range_key = "attempt_number"

  attributes = [
    { name = "message_id", type = "S" },
    { name = "attempt_number", type = "N" },
    { name = "recipient_id", type = "S" },
  ]

  global_secondary_indexes = [
    {
      name            = "recipient-index"
      hash_key        = "recipient_id"
      range_key       = "attempt_number"
      projection_type = "KEYS_ONLY"
    }
  ]

  ttl_attribute_name             = "expires_at"
  point_in_time_recovery_enabled = true
  deletion_protection_enabled    = var.deletion_protection_enabled

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "notifications"
  finops_workload    = "notifications"
  finops_cost_center = var.finops_cost_center
}
