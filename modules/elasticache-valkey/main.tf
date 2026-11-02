locals {
  is_production_env = contains(["prod", "producao", "production"], lower(var.environment))

  # Lógica dos alarmes:
  # 1. Se cloudwatch_alarm_enabled foi definido explicitamente, usa esse valor.
  # 2. Senão, cria alarmes apenas em produção.
  should_create_alarms = var.cloudwatch_alarm_enabled != null ? var.cloudwatch_alarm_enabled : local.is_production_env

  create_alarms = local.should_create_alarms && var.enable_cloudwatch_alarms && var.sns_topic_arn != ""
}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.valkey_name
}

################################################################################
# Replication group
################################################################################

resource "aws_elasticache_replication_group" "valkey" {
  replication_group_id       = var.valkey_name
  description                = "Valkey replication group for ${var.valkey_name}"
  engine                     = "valkey"
  engine_version             = var.valkey_engine_version
  node_type                  = var.valkey_node_type
  num_cache_clusters         = var.num_cache_nodes
  parameter_group_name       = var.valkey_parameter_group_name
  port                       = var.valkey_port
  subnet_group_name          = var.valkey_subnet_group
  security_group_ids         = [aws_security_group.valkey_sg.id]
  automatic_failover_enabled = var.multi_az_enabled || var.num_cache_nodes > 1
  multi_az_enabled           = var.multi_az_enabled

  # Criptografia em repouso e em trânsito
  at_rest_encryption_enabled = var.at_rest_encryption_enabled
  transit_encryption_enabled = var.transit_encryption_enabled
  transit_encryption_mode    = var.transit_encryption_enabled ? var.transit_encryption_mode : null
  auth_token                 = var.auth_token
  auth_token_update_strategy = var.auth_token != null ? var.auth_token_update_strategy : null

  tags = merge(
    module.finops_tags.tags,
    { Name = var.valkey_name },
    var.tags
  )
}

################################################################################
# Security group
################################################################################

resource "aws_security_group" "valkey_sg" {
  name        = "${var.valkey_name}-sg"
  description = "Security group for Valkey ElastiCache"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = var.valkey_port
    to_port     = var.valkey_port
    protocol    = "tcp"
    cidr_blocks = var.allowed_cidr_blocks
    description = "Allow Valkey access from specified CIDR blocks"
  }

  dynamic "ingress" {
    for_each = var.additional_ingress_rules
    content {
      from_port   = var.valkey_port
      to_port     = var.valkey_port
      protocol    = "tcp"
      cidr_blocks = ingress.value.cidr_blocks
      description = ingress.value.description
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${var.valkey_name}-sg" },
    var.tags
  )
}

################################################################################
# Alarmes do CloudWatch
################################################################################

resource "aws_cloudwatch_metric_alarm" "cpu_utilization" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "ElastiCache [${var.valkey_name}] High CPU Utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ElastiCache"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.cpu_threshold
  alarm_description   = "CPU Utilization over ${var.cpu_threshold}% for ElastiCache cluster ${var.valkey_name}"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    ReplicationGroupId = aws_elasticache_replication_group.valkey.id
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${var.valkey_name}-elasticache-cpu-alarm" },
    var.tags
  )
}

resource "aws_cloudwatch_metric_alarm" "memory_usage" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "ElastiCache [${var.valkey_name}] High Memory Usage"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "DatabaseMemoryUsagePercentage"
  namespace           = "AWS/ElastiCache"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.memory_usage_threshold
  alarm_description   = "Database memory usage over ${var.memory_usage_threshold}% for ElastiCache cluster ${var.valkey_name}. High memory usage may indicate need for scaling or data eviction"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    ReplicationGroupId = aws_elasticache_replication_group.valkey.id
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${var.valkey_name}-elasticache-memory-usage" },
    var.tags
  )
}

resource "aws_cloudwatch_metric_alarm" "current_connections" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "ElastiCache [${var.valkey_name}] High Current Connections"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CurrConnections"
  namespace           = "AWS/ElastiCache"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.current_connections_threshold
  alarm_description   = "Current connections over ${var.current_connections_threshold} for ElastiCache cluster ${var.valkey_name}. High connection count may indicate connection pooling issues or connection leaks"
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    ReplicationGroupId = aws_elasticache_replication_group.valkey.id
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${var.valkey_name}-elasticache-current-connections" },
    var.tags
  )
}
