output "bucket_id" {
  description = "Nome do bucket."
  value       = aws_s3_bucket.this.id
}

output "bucket_arn" {
  description = "ARN do bucket."
  value       = aws_s3_bucket.this.arn
}

output "bucket_domain_name" {
  description = "Domain name do bucket."
  value       = aws_s3_bucket.this.bucket_domain_name
}

output "bucket_regional_domain_name" {
  description = "Domain name regional do bucket."
  value       = aws_s3_bucket.this.bucket_regional_domain_name
}

output "cloudfront_distribution_id" {
  description = "ID da distribuição CloudFront (usado em invalidações)."
  value       = aws_cloudfront_distribution.this.id
}

output "cloudfront_distribution_arn" {
  description = "ARN da distribuição CloudFront."
  value       = aws_cloudfront_distribution.this.arn
}

output "cloudfront_distribution_domain_name" {
  description = "Domain name da distribuição (destino do CNAME ou alias)."
  value       = aws_cloudfront_distribution.this.domain_name
}

output "cloudfront_distribution_hosted_zone_id" {
  description = "Hosted zone ID da distribuição, para registro alias no Route 53."
  value       = aws_cloudfront_distribution.this.hosted_zone_id
}

output "cloudfront_distribution_etag" {
  description = "Versão atual (ETag) da distribuição."
  value       = aws_cloudfront_distribution.this.etag
}
