# O zip é gerado no plan/apply e não deve ser versionado.
data "archive_file" "orchestrator" {
  type        = "zip"
  source_file = "${path.module}/lambda/orchestrator.py"
  output_path = "${path.module}/.build/orchestrator.zip"
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.name}"
  retention_in_days = var.log_retention_days

  tags = local.tags
}

resource "aws_lambda_function" "orchestrator" {
  function_name    = local.name
  filename         = data.archive_file.orchestrator.output_path
  source_code_hash = data.archive_file.orchestrator.output_base64sha256
  role             = aws_iam_role.lambda.arn
  handler          = "orchestrator.handler"
  runtime          = "python3.12"
  timeout          = var.lambda_timeout
  memory_size      = var.lambda_memory_size

  environment {
    variables = {
      EKS_CLUSTER_NAME          = var.eks_cluster_name
      VERSIONS_AHEAD            = tostring(var.versions_ahead)
      AMI_ARCHITECTURE          = var.ami_architecture
      NAME_PREFIX               = var.name_prefix
      COMPONENT_ARN             = aws_imagebuilder_component.pci_hardening.arn
      INFRASTRUCTURE_CONFIG_ARN = aws_imagebuilder_infrastructure_configuration.this.arn
      KEEP_LAST_PER_VERSION     = tostring(var.keep_last_per_version)
      RESOURCE_TAGS_JSON        = jsonencode(local.tags)
      KMS_KEY_ARN               = var.kms_key_arn != null ? var.kms_key_arn : ""
      ROOT_VOLUME_SIZE_GIB      = tostring(var.root_volume_size_gib)
      ROOT_VOLUME_TYPE          = var.root_volume_type
      SLACK_WEBHOOK_SECRET_ARN  = var.slack_notifications_enabled ? aws_secretsmanager_secret.slack_webhook[0].arn : ""
      ARTIFACTS_BUCKET          = local.bucket_id
      SCRIPT_MD5                = aws_s3_object.hardening_script.etag
      TERMINATE_ON_FAILURE      = tostring(var.terminate_instance_on_failure)
    }
  }

  tags = local.tags

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy.lambda_exec,
  ]
}

# ---------------------------------------------------------------------------
# URL do Incoming Webhook do Slack. O valor real é definido manualmente
# (console ou CLI) após o apply; ignore_changes evita que o Terraform
# sobrescreva o valor real com o placeholder.
# ---------------------------------------------------------------------------
resource "aws_secretsmanager_secret" "slack_webhook" {
  count = var.slack_notifications_enabled ? 1 : 0

  name        = "${local.name}/slack-webhook-url"
  description = "URL do Incoming Webhook do Slack para notificacoes da esteira de hardening de AMIs do EKS"

  tags = local.tags
}

resource "aws_secretsmanager_secret_version" "slack_webhook" {
  count = var.slack_notifications_enabled ? 1 : 0

  secret_id     = aws_secretsmanager_secret.slack_webhook[0].id
  secret_string = "REPLACE_ME_AFTER_APPLY"

  lifecycle {
    ignore_changes = [secret_string]
  }
}
