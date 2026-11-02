module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.redis_name
}

locals {
  tags = merge(var.tags, module.finops_tags.tags)

  is_production_env = contains(["prod", "producao", "production"], lower(var.environment))

  # Alarmes:
  # 1. cloudwatch_alarm_enabled definido explicitamente vence;
  # 2. senão, liga automaticamente em produção.
  should_create_alarms = var.cloudwatch_alarm_enabled != null ? var.cloudwatch_alarm_enabled : local.is_production_env
  create_alarms        = local.should_create_alarms && var.enable_cloudwatch_alarms && var.sns_topic_arn != ""
}

# ---------------------------------------------------------------------------
# Cluster Redis e security group
# ---------------------------------------------------------------------------
resource "aws_elasticache_cluster" "redis" {
  cluster_id           = var.redis_name
  engine               = "redis"
  node_type            = var.redis_node_type
  num_cache_nodes      = var.num_cache_nodes
  parameter_group_name = var.redis_parameter_group_name
  engine_version       = var.redis_engine_version
  port                 = var.redis_port
  subnet_group_name    = var.redis_subnet_group
  security_group_ids   = [aws_security_group.redis_sg.id]

  snapshot_retention_limit = var.snapshot_retention_limit
  maintenance_window       = var.maintenance_window

  tags = merge(local.tags, { Name = var.redis_name })
}

resource "aws_security_group" "redis_sg" {
  name        = "${var.redis_name}-sg"
  description = "Security group for Redis ElastiCache"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = var.redis_port
    to_port     = var.redis_port
    protocol    = "tcp"
    cidr_blocks = var.allowed_cidr_blocks
    description = "Allow Redis access from specified CIDR blocks"
  }

  # Regras extras com descrição própria (ex.: separar o CIDR de uma VPN).
  dynamic "ingress" {
    for_each = var.additional_ingress_rules
    content {
      from_port   = var.redis_port
      to_port     = var.redis_port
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

  tags = merge(local.tags, { Name = var.redis_name })
}

# ---------------------------------------------------------------------------
# Alarmes do CloudWatch (padrão: só em produção e com tópico SNS informado)
# ---------------------------------------------------------------------------
resource "aws_cloudwatch_metric_alarm" "cpu_utilization" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "ElastiCache [${var.redis_name}] High CPU Utilization"
  alarm_description   = "CPU acima de ${var.cpu_threshold}% no cluster ElastiCache ${var.redis_name}."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  datapoints_to_alarm = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_threshold
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  ok_actions                = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    CacheClusterId = aws_elasticache_cluster.redis.cluster_id
  }

  tags = merge(local.tags, { Name = "${var.redis_name}-elasticache-cpu-alarm" })
}

resource "aws_cloudwatch_metric_alarm" "memory_usage" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "ElastiCache [${var.redis_name}] High Memory Usage"
  alarm_description   = "Uso de memória acima de ${var.memory_usage_threshold}% no cluster ElastiCache ${var.redis_name}. Pode indicar necessidade de escalar ou de política de eviction."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  datapoints_to_alarm = 2
  metric_name         = "DatabaseMemoryUsagePercentage"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = var.memory_usage_threshold
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  ok_actions                = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    CacheClusterId = aws_elasticache_cluster.redis.cluster_id
  }

  tags = merge(local.tags, { Name = "${var.redis_name}-elasticache-memory-usage" })
}

resource "aws_cloudwatch_metric_alarm" "current_connections" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "ElastiCache [${var.redis_name}] High Current Connections"
  alarm_description   = "Conexões acima de ${var.current_connections_threshold} no cluster ElastiCache ${var.redis_name}. Pode indicar problema de pool ou vazamento de conexões."
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  datapoints_to_alarm = 2
  metric_name         = "CurrConnections"
  namespace           = "AWS/ElastiCache"
  period              = 300
  statistic           = "Average"
  threshold           = var.current_connections_threshold
  actions_enabled     = true

  alarm_actions             = [var.sns_topic_arn]
  ok_actions                = [var.sns_topic_arn]
  insufficient_data_actions = []

  dimensions = {
    CacheClusterId = aws_elasticache_cluster.redis.cluster_id
  }

  tags = merge(local.tags, { Name = "${var.redis_name}-elasticache-current-connections" })
}
