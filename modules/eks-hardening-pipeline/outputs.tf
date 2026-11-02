output "lambda_function_name" {
  description = "Nome da Lambda orquestradora."
  value       = aws_lambda_function.orchestrator.function_name
}

output "lambda_function_arn" {
  description = "ARN da Lambda orquestradora."
  value       = aws_lambda_function.orchestrator.arn
}

output "component_arn" {
  description = "ARN do component de hardening do Image Builder."
  value       = aws_imagebuilder_component.pci_hardening.arn
}

output "infrastructure_configuration_arn" {
  description = "ARN da infrastructure configuration do Image Builder."
  value       = aws_imagebuilder_infrastructure_configuration.this.arn
}

output "artifacts_bucket_id" {
  description = "Nome do bucket S3 de artefatos (criado ou existente)."
  value       = local.bucket_id
}

output "build_instance_role_arn" {
  description = "ARN da role IAM da instância de build."
  value       = aws_iam_role.build_instance.arn
}

output "lambda_role_arn" {
  description = "ARN da role IAM da Lambda orquestradora."
  value       = aws_iam_role.lambda.arn
}

output "slack_webhook_secret_arn" {
  description = "ARN do secret com a URL do webhook do Slack (null quando desligado)."
  value       = try(aws_secretsmanager_secret.slack_webhook[0].arn, null)
}

output "hardening_script_etag" {
  description = "ETag (md5) do scripts/hardening.sh publicado; é o valor da tag script-md5 das AMIs geradas com ele."
  value       = aws_s3_object.hardening_script.etag
}

output "hardening_script_version_id" {
  description = "VersionId do scripts/hardening.sh publicado no bucket versionado."
  value       = aws_s3_object.hardening_script.version_id
}
