output "trail_arn" {
  description = "ARN do trail organizacional."
  value       = aws_cloudtrail.organization.arn
}

output "log_bucket_name" {
  description = "Bucket que recebe os logs (fonte para o SIEM)."
  value       = aws_s3_bucket.cloudtrail.id
}

output "kms_key_arn" {
  description = "ARN da chave KMS dos logs (o consumidor do SIEM precisa de kms:Decrypt)."
  value       = aws_kms_key.cloudtrail.arn
}
