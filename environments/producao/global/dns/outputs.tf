output "zone_id" {
  description = "ID da hosted zone pública."
  value       = aws_route53_zone.public.zone_id
}

output "name_servers" {
  description = "Name servers da zona (cadastrar no registrador ou delegar a partir da zona pai)."
  value       = aws_route53_zone.public.name_servers
}

output "certificate_arn" {
  description = "ARN do certificado ACM já validado."
  value       = aws_acm_certificate_validation.this.certificate_arn
}
