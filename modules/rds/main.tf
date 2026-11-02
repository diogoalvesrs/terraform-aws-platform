locals {
  is_production_env = contains(["prod", "producao", "production"], lower(var.environment))

  # Lógica dos alarmes:
  # 1. Se cloudwatch_alarm_enabled foi definido explicitamente, usa esse valor.
  # 2. Senão, cria alarmes apenas em produção.
  should_create_alarms = var.cloudwatch_alarm_enabled != null ? var.cloudwatch_alarm_enabled : local.is_production_env

  create_alarms = local.should_create_alarms && var.enable_cloudwatch_alarms && var.sns_topic_arn != ""

  # Base dos alarmes de espaço livre: o teto do storage autoscaling
  # (max_allocated_storage) quando ele existe, senão o storage alocado. O
  # autoscaling aumenta o disco sozinho quando sobra pouco espaço; medir sobre o
  # valor inicial faria o alarme disparar a cada crescimento normal, e o risco
  # real é chegar perto do teto, quando o autoscaling não tem mais para onde ir.
  storage_base_gb            = var.max_allocated_storage > 0 ? var.max_allocated_storage : var.allocated_storage
  storage_critical_threshold = local.storage_base_gb * 1024 * 1024 * 1024 * (var.storage_critical_percentage / 100)
  storage_warning_threshold  = local.storage_base_gb * 1024 * 1024 * 1024 * (var.storage_warning_percentage / 100)

  # Os alarmes avisam ao disparar e ao voltar ao normal.
  alarm_actions = [var.sns_topic_arn]

  parameter_group_family = var.parameter_group_family != null ? var.parameter_group_family : (var.engine == "postgres" ? "postgres17" : "mysql8.4")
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
# Instância
################################################################################

resource "aws_db_instance" "this" {
  identifier            = var.identifier
  engine                = var.engine
  engine_version        = var.engine_version
  instance_class        = var.instance_class
  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = var.storage_type
  storage_encrypted     = var.storage_encrypted
  db_name               = var.db_name
  username              = var.username

  # Senha master gerada e guardada pelo próprio RDS em um segredo do Secrets
  # Manager (com rotação gerenciada). A senha não passa pelo Terraform nem
  # fica no state. O ARN do segredo sai em master_user_secret_arn.
  manage_master_user_password = true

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
  # name_prefix + create_before_destroy: ao trocar a família (upgrade major) o
  # grupo novo é criado antes de remover o antigo, que ainda está associado à
  # instância. Com nome fixo a troca falharia por conflito de nome.
  name_prefix = "${var.identifier}-"
  family      = local.parameter_group_family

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

  lifecycle {
    create_before_destroy = true
  }
}

################################################################################
# Alarmes do CloudWatch
################################################################################

# CPU acima do limite em 3 de 3 períodos de 5 minutos (15 minutos seguidos).
resource "aws_cloudwatch_metric_alarm" "cpu_alarm" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "RDS [${var.identifier}] High CPU Utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  datapoints_to_alarm = 3
  statistic           = "Average"
  threshold           = var.cpu_threshold
  alarm_description   = "CPU Utilization over ${var.cpu_threshold}% for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-cpu-alarm" })
}

# Espaço livre: sem dado é tratado como violação (breaching), porque a métrica
# sumir em um alarme de disco é motivo para olhar, não para ficar em silêncio.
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
  alarm_description   = "Free storage space is critically low (<= ${var.storage_critical_percentage}% of ${local.storage_base_gb} GB) for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "breaching"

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
  alarm_description   = "Free storage space is low (<= ${var.storage_warning_percentage}% of ${local.storage_base_gb} GB) for RDS instance ${var.identifier}"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "breaching"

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

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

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

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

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

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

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

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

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

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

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

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.this.identifier
  }

  tags = merge(var.tags, module.finops_tags.tags, { Name = "${var.identifier}-rds-database-connections" })
}
