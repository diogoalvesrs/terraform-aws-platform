locals {
  is_production_env = contains(["prod", "producao", "production"], lower(var.environment))

  # Lógica dos alarmes:
  # 1. Se cloudwatch_alarm_enabled foi definido explicitamente, usa esse valor.
  # 2. Senão, cria alarmes apenas em produção.
  should_create_alarms = var.cloudwatch_alarm_enabled != null ? var.cloudwatch_alarm_enabled : local.is_production_env

  create_alarms = local.should_create_alarms && var.enable_cloudwatch_alarms && var.sns_topic_arn != ""

  # As métricas de host e de engine do ElastiCache são publicadas por nó
  # (dimensão CacheClusterId). Os IDs dos member_clusters seguem o padrão
  # <replication_group_id>-001, -002..., então são calculados aqui: o atributo
  # member_clusters só é conhecido depois do apply e não serve de chave de
  # for_each no primeiro plan.
  member_cluster_ids = [for i in range(var.num_cache_nodes) : format("%s-%03d", var.valkey_name, i + 1)]
  alarm_nodes        = local.create_alarms ? toset(local.member_cluster_ids) : toset([])

  # ReplicationLag só existe em réplica. O papel de cada nó muda no failover,
  # então o alarme vai para todos os nós quando há réplica, e o nó que estiver
  # como primário simplesmente não publica a métrica (treat_missing_data
  # notBreaching).
  replication_lag_nodes = var.num_cache_nodes > 1 ? local.alarm_nodes : toset([])

  alarm_actions = [var.sns_topic_arn]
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

  # Snapshots diários e janela de manutenção fixas (UTC), fora do horário de pico.
  snapshot_retention_limit = var.snapshot_retention_limit
  snapshot_window          = var.snapshot_retention_limit > 0 ? var.snapshot_window : null
  maintenance_window       = var.maintenance_window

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
# Alarmes do CloudWatch (um por nó, dimensão CacheClusterId)
################################################################################

# CPU do host. Em nós pequenos (2 vCPUs) inclui o trabalho do sistema.
resource "aws_cloudwatch_metric_alarm" "cpu_utilization" {
  for_each = local.alarm_nodes

  alarm_name          = "ElastiCache [${each.key}] High CPU Utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ElastiCache"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.cpu_threshold
  alarm_description   = "CPU Utilization over ${var.cpu_threshold}% for ElastiCache node ${each.key} (${var.valkey_name})"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

  dimensions = {
    CacheClusterId = each.key
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${each.key}-elasticache-cpu-alarm" },
    var.tags
  )

  depends_on = [aws_elasticache_replication_group.valkey]
}

# CPU da thread principal do Valkey, que é o gargalo real do engine.
resource "aws_cloudwatch_metric_alarm" "engine_cpu_utilization" {
  for_each = local.alarm_nodes

  alarm_name          = "ElastiCache [${each.key}] High Engine CPU Utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "EngineCPUUtilization"
  namespace           = "AWS/ElastiCache"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.engine_cpu_threshold
  alarm_description   = "Engine CPU Utilization over ${var.engine_cpu_threshold}% for ElastiCache node ${each.key} (${var.valkey_name})"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

  dimensions = {
    CacheClusterId = each.key
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${each.key}-elasticache-engine-cpu-alarm" },
    var.tags
  )

  depends_on = [aws_elasticache_replication_group.valkey]
}

resource "aws_cloudwatch_metric_alarm" "memory_usage" {
  for_each = local.alarm_nodes

  alarm_name          = "ElastiCache [${each.key}] High Memory Usage"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "DatabaseMemoryUsagePercentage"
  namespace           = "AWS/ElastiCache"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.memory_usage_threshold
  alarm_description   = "Database memory usage over ${var.memory_usage_threshold}% for ElastiCache node ${each.key} (${var.valkey_name}). High memory usage may indicate need for scaling or data eviction"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

  dimensions = {
    CacheClusterId = each.key
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${each.key}-elasticache-memory-usage" },
    var.tags
  )

  depends_on = [aws_elasticache_replication_group.valkey]
}

# Chaves removidas por falta de memória: sinal de que o cache está pequeno.
resource "aws_cloudwatch_metric_alarm" "evictions" {
  for_each = local.alarm_nodes

  alarm_name          = "ElastiCache [${each.key}] Evictions"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "Evictions"
  namespace           = "AWS/ElastiCache"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Sum"
  threshold           = var.evictions_threshold
  alarm_description   = "More than ${var.evictions_threshold} evictions in 5 minutes for ElastiCache node ${each.key} (${var.valkey_name}). The cache is running out of memory"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  dimensions = {
    CacheClusterId = each.key
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${each.key}-elasticache-evictions" },
    var.tags
  )

  depends_on = [aws_elasticache_replication_group.valkey]
}

# Atraso da réplica em relação ao primário (segundos). Só criado com réplica.
resource "aws_cloudwatch_metric_alarm" "replication_lag" {
  for_each = local.replication_lag_nodes

  alarm_name          = "ElastiCache [${each.key}] Replication Lag High"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "ReplicationLag"
  namespace           = "AWS/ElastiCache"
  period              = 60
  datapoints_to_alarm = 3
  statistic           = "Maximum"
  threshold           = var.replication_lag_threshold
  alarm_description   = "Replication lag over ${var.replication_lag_threshold}s for ElastiCache node ${each.key} (${var.valkey_name}). Reads from replicas may return stale data"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  dimensions = {
    CacheClusterId = each.key
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${each.key}-elasticache-replication-lag" },
    var.tags
  )

  depends_on = [aws_elasticache_replication_group.valkey]
}

resource "aws_cloudwatch_metric_alarm" "current_connections" {
  for_each = local.alarm_nodes

  alarm_name          = "ElastiCache [${each.key}] High Current Connections"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CurrConnections"
  namespace           = "AWS/ElastiCache"
  period              = 300
  datapoints_to_alarm = 2
  statistic           = "Average"
  threshold           = var.current_connections_threshold
  alarm_description   = "Current connections over ${var.current_connections_threshold} for ElastiCache node ${each.key} (${var.valkey_name}). High connection count may indicate connection pooling issues or connection leaks"
  actions_enabled     = true

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []
  treat_missing_data        = "missing"

  dimensions = {
    CacheClusterId = each.key
  }

  tags = merge(
    module.finops_tags.tags,
    { Name = "${each.key}-elasticache-current-connections" },
    var.tags
  )

  depends_on = [aws_elasticache_replication_group.valkey]
}
