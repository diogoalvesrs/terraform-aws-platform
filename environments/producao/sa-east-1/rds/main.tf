# PostgreSQL do orders-api. O modulo cria a instancia, o subnet group, o
# security group, o parameter group (a partir de "parameters") e os alarmes
# basicos do CloudWatch (CPU, armazenamento, memoria, swap, conexoes). A
# senha master e gerada e guardada pelo proprio RDS no Secrets Manager
# (manage_master_user_password), sem passar pelo state.
module "orders_db" {
  source = "../../../../modules/rds"

  identifier  = "acme-producao-orders-api"
  environment = var.environment

  engine                 = "postgres"
  engine_version         = "17" # so a major; as minors vem do auto_minor_version_upgrade
  parameter_group_family = "postgres17"
  instance_class         = var.instance_class
  multi_az               = var.multi_az

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name  = "orders"
  username = "orders_admin"
  port     = 5432

  # Camada data da VPC (sem rota de saída). O security group só aceita a
  # camada app na porta 5432, o mesmo recorte que a NACL da camada data aplica.
  vpc_id              = data.terraform_remote_state.network.outputs.vpc_id
  subnet_ids          = data.terraform_remote_state.network.outputs.data_subnet_ids
  allowed_cidr_blocks = data.terraform_remote_state.network.outputs.app_subnet_cidrs
  publicly_accessible = false

  # Backup, manutencao e protecao.
  backup_retention_period    = var.backup_retention_period
  backup_window              = "04:00-05:00"
  maintenance_window         = "Tue:05:30-Tue:07:30"
  auto_minor_version_upgrade = true
  deletion_protection        = var.deletion_protection
  skip_final_snapshot        = var.skip_final_snapshot
  copy_tags_to_snapshot      = true
  apply_immediately          = false

  performance_insights_enabled = var.performance_insights_enabled

  # Parameter group: forca TLS e registra comandos lentos.
  parameters = [
    {
      name  = "rds.force_ssl"
      value = "1"
    },
    {
      name  = "log_min_duration_statement"
      value = "1000"
    },
    {
      name         = "client_encoding"
      value        = "UTF8"
      apply_method = "pending-reboot"
    },
  ]

  # Alarmes enviados ao topico de alertas da stack monitoring.
  enable_cloudwatch_alarms    = true
  cloudwatch_alarm_enabled    = true
  sns_topic_arn               = data.terraform_remote_state.monitoring.outputs.alerts_topic_arn
  cpu_threshold               = 85
  storage_critical_percentage = 10
  storage_warning_percentage  = 20

  # db.t4g.medium (4 GiB) tem max_connections perto de 400 no PostgreSQL
  # (LEAST(DBInstanceClassMemory/9531392, 5000)). O alarme avisa em ~80%.
  database_connections_threshold = 320

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}

# Nome estável na zona privada do ambiente (ex.: orders-db.internal.example.com).
# As aplicações usam este nome, e trocar a instância (restore, blue/green) só
# muda o alvo do CNAME.
resource "aws_route53_record" "orders_db" {
  zone_id = data.terraform_remote_state.network.outputs.internal_zone_id
  name    = "orders-db.${data.terraform_remote_state.network.outputs.internal_zone_name}"
  type    = "CNAME"
  ttl     = 60
  records = [module.orders_db.address]
}
