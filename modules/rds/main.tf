locals {
  is_production_env = contains(["prod", "producao", "production"], lower(var.environment))

  # Lógica dos alarmes:
  # 1. Se cloudwatch_alarm_enabled foi definido explicitamente, usa esse valor.
  # 2. Senão, cria alarmes apenas em produção.
  should_create_alarms = var.cloudwatch_alarm_enabled != null ? var.cloudwatch_alarm_enabled : local.is_production_env

  create_alarms = local.should_create_alarms && var.enable_cloudwatch_alarms && var.sns_topic_arn != ""

  # Transforma GB em bytes e aplica os percentuais de espaço livre
  storage_critical_threshold = var.allocated_storage * 1024 * 1024 * 1024 * (var.storage_critical_percentage / 100)
  storage_warning_threshold  = var.allocated_storage * 1024 * 1024 * 1024 * (var.storage_warning_percentage / 100)

  parameter_group_family = var.parameter_group_family != null ? var.parameter_group_family : (var.engine == "postgres" ? "postgres18" : "mysql8.4")
}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.identifier
}

################################################################################
# Senha master gerada (nunca escrita no código)
################################################################################

resource "random_password" "db_password" {
  length           = var.password_length
  special          = true
  override_special = var.override_special
}

################################################################################
# Instância
################################################################################

resource "aws_db_instance" "this" {
  identifier                            = var.identifier
  engine                                = var.engine
  engine_version                        = var.engine_version
  instance_class                        = var.instance_class
  allocated_storage                     = var.allocated_storage
  max_allocated_storage                 = var.max_allocated_storage
  storage_type                          = var.storage_type
  storage_encrypted                     = var.storage_encrypted
  db_name                               = var.db_name
  username                              = var.username
  password                              = random_password.db_password.result
  port                                  = var.port
  parameter_group_name                  = var.parameter_group_name_override != null ? var.parameter_group_name_override : aws_db_parameter_group.this.name
  db_subnet_group_name                  = aws_db_subnet_group.this.id
  vpc_security_group_ids                = [aws_security_group.this.id]
  multi_az                              = var.multi_az
  publicly_accessible                   = var.publicly_accessible
  apply_immediately                     = var.apply_immediately
  allow_major_version_upgrade           = var.allow_major_version_upgrade
  auto_minor_version_upgrade            = var.auto_minor_version_upgrade
  deletion_protection                   = var.deletion_protection
  backup_retention_period               = var.backup_retention_period
  backup_window                         = var.backup_window
  maintenance_window                    = var.maintenance_window
  skip_final_snapshot                   = var.skip_final_snapshot
  final_snapshot_identifier             = var.skip_final_snapshot ? null : "${var.identifier}-final-snapshot"
  copy_tags_to_snapshot                 = var.copy_tags_to_snapshot
  performance_insights_enabled          = var.performance_insights_enabled
  performance_insights_retention_period = var.performance_insights_enabled ? var.performance_insights_retention_period : null
  monitoring_interval                   = var.monitoring_interval
  monitoring_role_arn                   = var.monitoring_interval > 0 ? var.monitoring_role_arn : null

  tags = merge(
    var.tags,
    module.finops_tags.tags,
    { Name = var.identifier }
  )

  lifecycle {
    # A senha pode ser rotacionada fora do Terraform sem gerar drift
    ignore_changes = [password]
  }
}

resource "aws_db_subnet_group" "this" {
  name        = "${var.identifier}-subnet-group"
  description = "Subnet group for RDS instance ${var.identifier}"
  subnet_ids  = var.subnet_ids

  tags = merge(
    var.tags,
    module.finops_tags.tags,
    { Name = "${var.identifier}-subnet-group" }
  )
}

resource "aws_security_group" "this" {
  name        = "${var.identifier}-rds-sg"
  description = "Security group for RDS instance ${var.identifier}"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = var.port
    to_port     = var.port
    protocol    = "tcp"
    cidr_blocks = var.allowed_cidr_blocks
    description = "Allow database access from specified CIDR blocks"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(
    var.tags,
    module.finops_tags.tags,
    { Name = "${var.identifier}-sg" }
  )
}

resource "aws_db_parameter_group" "this" {
  name   = "${var.identifier}-parameter-group"
  family = local.parameter_group_family

  dynamic "parameter" {
    for_each = var.parameters
    content {
      name         = parameter.value.name
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  tags = merge(
    var.tags,
    module.finops_tags.tags,
    { Name = "${var.identifier}-parameter-group" }
  )
}

################################################################################
# Alarmes do CloudWatch
################################################################################

resource "aws_cloudwatch_metric_alarm" "cpu_alarm" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] High CPU Utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 30
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 15
  statistic           = "Average"
  threshold           = var.cpu_threshold
  alarm_description   = "CPU Utilization over ${var.cpu_threshold}% for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-cpu-alarm" })
}

resource "aws_cloudwatch_metric_alarm" "storage_critical" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] Free Storage Space Critical"
  comparison_operator = "LessThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 1
  statistic           = "Average"
  threshold           = local.storage_critical_threshold
  alarm_description   = "Free storage space is critically low (<= ${var.storage_critical_percentage}%) for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-storage-critical" })
}

resource "aws_cloudwatch_metric_alarm" "storage_warning" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] Free Storage Space Warning"
  comparison_operator = "LessThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 1
  statistic           = "Average"
  threshold           = local.storage_warning_threshold
  alarm_description   = "Free storage space is low (<= ${var.storage_warning_percentage}%) for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-storage-warning" })
}

resource "aws_cloudwatch_metric_alarm" "disk_queue_depth" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] Disk Queue Depth High"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "DiskQueueDepth"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 1
  statistic           = "Average"
  threshold           = var.disk_queue_depth_threshold
  alarm_description   = "Disk Queue Depth is High (> ${var.disk_queue_depth_threshold}) for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-disk-queue-depth-warning" })
}

resource "aws_cloudwatch_metric_alarm" "freeable_memory_alarm" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] Freeable Memory low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 30
  metric_name         = "FreeableMemory"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 15
  statistic           = "Average"
  threshold           = var.freeable_memory_threshold
  alarm_description   = "Freeable Memory is low (< ${var.freeable_memory_threshold} bytes) for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-freeable-memory-alarm" })
}

resource "aws_cloudwatch_metric_alarm" "swap_alarm" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] Swap Utilization High"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 30
  metric_name         = "SwapUsage"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 15
  statistic           = "Average"
  threshold           = var.swap_threshold
  alarm_description   = "Swap usage is over ${var.swap_threshold} bytes for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-swap-alarm" })
}

# Métricas de DBLoad dependem do Performance Insights
resource "aws_cloudwatch_metric_alarm" "dbload_cpu" {
  count = local.create_alarms && var.performance_insights_enabled ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] DBLoad CPU High"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "DBLoadCPU"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.dbload_cpu_threshold
  alarm_description   = "DBLoad CPU over ${var.dbload_cpu_threshold} for RDS instance ${var.identifier}. Indicates queries consuming high CPU, possible need for optimization or indexes"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-dbload-cpu" })
}

resource "aws_cloudwatch_metric_alarm" "dbload" {
  count = local.create_alarms && var.performance_insights_enabled ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] DBLoad High"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "DBLoad"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.dbload_threshold
  alarm_description   = "DBLoad over ${var.dbload_threshold} for RDS instance ${var.identifier}. Indicates database overload, may cause slowness and timeouts in applications"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-dbload" })
}

resource "aws_cloudwatch_metric_alarm" "database_connections_high" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] Database Connections High"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.database_connections_threshold
  alarm_description   = "Database connections over ${var.database_connections_threshold} for RDS instance ${var.identifier}. High connection count may indicate connection pooling issues or connection leaks"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-database-connections" })
}
