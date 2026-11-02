provider "aws" {
  region = "sa-east-1"
}

module "orders_db" {
  source = "../../"

  identifier = "acme-producao-orders-api-db"
  engine     = "postgres"
  db_name    = "orders"

  vpc_id              = "vpc-0a1b2c3d4e5f60000"
  subnet_ids          = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  allowed_cidr_blocks = ["10.10.0.0/16"]

  environment = "producao"

  # Produção: Multi-AZ, backups e proteção contra exclusão
  multi_az                     = true
  backup_retention_period      = 7
  deletion_protection          = true
  skip_final_snapshot          = false
  copy_tags_to_snapshot        = true
  performance_insights_enabled = true

  parameters = [
    { name = "rds.force_ssl", value = "1" },
    { name = "log_min_duration_statement", value = "1000" },
  ]

  # Alarmes são criados automaticamente em produção quando há tópico SNS
  sns_topic_arn = "arn:aws:sns:sa-east-1:111111111111:acme-producao-alerts"

  finops_service = "orders-api"
}

output "endpoint" {
  value = module.orders_db.endpoint
}
