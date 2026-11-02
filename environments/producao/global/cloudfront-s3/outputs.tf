output "bucket_id" {
  description = "Bucket de origem dos assets."
  value       = module.static_assets.bucket_id
}

output "cloudfront_distribution_id" {
  description = "ID da distribuicao (usado em invalidacoes)."
  value       = module.static_assets.cloudfront_distribution_id
}

output "cloudfront_domain_name" {
  description = "Dominio *.cloudfront.net da distribuicao."
  value       = module.static_assets.cloudfront_distribution_domain_name
}

output "url" {
  description = "URL publica dos assets."
  value       = "https://${local.domain_name}"
}

output "acm_certificate_arn" {
  description = "Certificado (us-east-1) usado pela distribuicao."
  value       = aws_acm_certificate_validation.this.certificate_arn
}
