provider "aws" {
  region = "sa-east-1"
}

module "orders_table" {
  source = "../../"

  table_name   = "acme-producao-orders"
  app_local    = "producao"
  finops_owner = "payments-team"

  hash_key  = "order_id"
  range_key = "created_at"

  attributes = [
    { name = "order_id", type = "S" },
    { name = "created_at", type = "N" },
    { name = "customer_id", type = "S" },
  ]

  global_secondary_indexes = [
    {
      name      = "by-customer"
      hash_key  = "customer_id"
      range_key = "created_at"
    }
  ]

  # expires_at não entra em attributes: TTL não é chave.
  ttl_attribute_name = "expires_at"

  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"
}

output "table_arn" {
  value = module.orders_table.table_arn
}
