# Flow logs da VPC.
# Padrão FinOps: destino S3 em Parquet (bem mais barato que ingerir no CloudWatch Logs),
# criptografia SSE-S3 (sem custo por requisição de KMS) e ciclo de vida até a retenção configurada.

locals {
  flow_logs_to_s3 = var.flow_logs_destination == "s3"
  flow_logs_cw    = var.flow_logs_destination == "cloud-watch-logs"

  # Transições de classe do bucket por idade do objeto.
  flow_logs_transitions = [
    { days = 30, storage_class = "STANDARD_IA" },
    { days = 90, storage_class = "GLACIER_IR" },
  ]
}

################################################################################
# Destino S3
################################################################################

resource "aws_s3_bucket" "flow_logs" {
  count = local.flow_logs_to_s3 ? 1 : 0

  bucket = "${var.name}-vpc-flow-logs-${data.aws_caller_identity.current.account_id}"
  tags   = merge(local.tags, { Name = "${var.name}-vpc-flow-logs" })
}

resource "aws_s3_bucket_public_access_block" "flow_logs" {
  count = local.flow_logs_to_s3 ? 1 : 0

  bucket                  = aws_s3_bucket.flow_logs[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "flow_logs" {
  count = local.flow_logs_to_s3 ? 1 : 0

  bucket = aws_s3_bucket.flow_logs[0].id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "flow_logs" {
  count = local.flow_logs_to_s3 ? 1 : 0

  bucket = aws_s3_bucket.flow_logs[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "flow_logs" {
  count = local.flow_logs_to_s3 ? 1 : 0

  bucket = aws_s3_bucket.flow_logs[0].id

  rule {
    id     = "custo-por-idade"
    status = "Enabled"

    filter {}

    # Só entra a transição cujo dia fica antes da expiração. Com retenção curta
    # (ex.: 30 dias em homologação) os objetos ficam no Standard e só expiram.
    dynamic "transition" {
      for_each = [for t in local.flow_logs_transitions : t if var.flow_logs_retention_days > t.days]
      content {
        days          = transition.value.days
        storage_class = transition.value.storage_class
      }
    }

    expiration {
      days = var.flow_logs_retention_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

data "aws_iam_policy_document" "flow_logs_bucket" {
  count = local.flow_logs_to_s3 ? 1 : 0

  statement {
    sid       = "EntregaDosFlowLogs"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.flow_logs[0].arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }

  statement {
    sid       = "LeituraDaAclPelaEntrega"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.flow_logs[0].arn]

    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }
  }

  statement {
    sid       = "SomenteTLS"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.flow_logs[0].arn, "${aws_s3_bucket.flow_logs[0].arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "flow_logs" {
  count = local.flow_logs_to_s3 ? 1 : 0

  bucket = aws_s3_bucket.flow_logs[0].id
  policy = data.aws_iam_policy_document.flow_logs_bucket[0].json

  depends_on = [aws_s3_bucket_public_access_block.flow_logs]
}

resource "aws_flow_log" "s3" {
  count = local.flow_logs_to_s3 ? 1 : 0

  vpc_id                   = aws_vpc.this.id
  traffic_type             = var.flow_logs_traffic_type
  log_destination_type     = "s3"
  log_destination          = aws_s3_bucket.flow_logs[0].arn
  max_aggregation_interval = 600

  destination_options {
    file_format                = "parquet"
    hive_compatible_partitions = true
    per_hour_partition         = true
  }

  tags = merge(local.tags, { Name = "${var.name}-flow-logs" })

  depends_on = [aws_s3_bucket_policy.flow_logs]
}

################################################################################
# Destino CloudWatch Logs (opcional, mais caro; útil para alertas em tempo real)
################################################################################

resource "aws_cloudwatch_log_group" "flow_logs" {
  count = local.flow_logs_cw ? 1 : 0

  name              = "/vpc/${var.name}/flow-logs"
  retention_in_days = var.flow_logs_retention_days
  log_group_class   = "INFREQUENT_ACCESS"
  tags              = local.tags
}

data "aws_iam_policy_document" "flow_logs_assume" {
  count = local.flow_logs_cw ? 1 : 0

  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "flow_logs" {
  count = local.flow_logs_cw ? 1 : 0

  name               = "${var.name}-vpc-flow-logs"
  assume_role_policy = data.aws_iam_policy_document.flow_logs_assume[0].json
  tags               = local.tags
}

data "aws_iam_policy_document" "flow_logs_cw" {
  count = local.flow_logs_cw ? 1 : 0

  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${aws_cloudwatch_log_group.flow_logs[0].arn}:*"]
  }
}

resource "aws_iam_role_policy" "flow_logs" {
  count = local.flow_logs_cw ? 1 : 0

  name   = "escrever-flow-logs"
  role   = aws_iam_role.flow_logs[0].id
  policy = data.aws_iam_policy_document.flow_logs_cw[0].json
}

resource "aws_flow_log" "cloudwatch" {
  count = local.flow_logs_cw ? 1 : 0

  vpc_id                   = aws_vpc.this.id
  traffic_type             = var.flow_logs_traffic_type
  log_destination_type     = "cloud-watch-logs"
  log_destination          = aws_cloudwatch_log_group.flow_logs[0].arn
  iam_role_arn             = aws_iam_role.flow_logs[0].arn
  max_aggregation_interval = 600

  tags = merge(local.tags, { Name = "${var.name}-flow-logs" })
}
