output "bucket_id" {
  description = "Nome do bucket."
  value       = aws_s3_bucket.this.id
}

output "bucket_arn" {
  description = "ARN do bucket."
  value       = aws_s3_bucket.this.arn
}

output "bucket_domain_name" {
  description = "Domínio do bucket."
  value       = aws_s3_bucket.this.bucket_domain_name
}

output "bucket_regional_domain_name" {
  description = "Domínio regional do bucket (use em origens do CloudFront)."
  value       = aws_s3_bucket.this.bucket_regional_domain_name
}
