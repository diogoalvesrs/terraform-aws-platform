# Relação com a VPC: nenhuma. Esta é a zona pública do domínio. A zona privada
# (nomes internos como orders-db e orders-cache) fica na stack network, associada
# à VPC.

################################################################################
# Hosted zone pública
################################################################################

resource "aws_route53_zone" "public" {
  name    = var.domain_name
  comment = "Zona publica do ambiente ${var.environment}"
}

################################################################################
# Record de exemplo: CAA (só a Amazon pode emitir certificados para o domínio)
################################################################################

resource "aws_route53_record" "caa" {
  zone_id = aws_route53_zone.public.zone_id
  name    = var.domain_name
  type    = "CAA"
  ttl     = 3600

  records = [
    "0 issue \"amazon.com\"",
    "0 issuewild \"amazon.com\"",
  ]
}

################################################################################
# Certificado ACM (domínio e curinga) validado por DNS
################################################################################

resource "aws_acm_certificate" "this" {
  domain_name               = var.domain_name
  subject_alternative_names = ["*.${var.domain_name}"]
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# Domínio e curinga geram o mesmo registro de validação; o for_each por nome
# evita duplicar.
resource "aws_route53_record" "acm_validation" {
  for_each = {
    for dvo in aws_acm_certificate.this.domain_validation_options : dvo.resource_record_name => {
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }...
  }

  zone_id         = aws_route53_zone.public.zone_id
  name            = each.key
  type            = each.value[0].type
  ttl             = 300
  records         = [each.value[0].record]
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "this" {
  certificate_arn         = aws_acm_certificate.this.arn
  validation_record_fqdns = [for r in aws_route53_record.acm_validation : r.fqdn]
}

################################################################################
# Delegação da zona de homologação (hml.example.com)
################################################################################

# A zona hml.example.com fica na conta de homologação (stack
# homologacao/global/dns). Sem este NS na zona pai, os nomes de homologação não
# resolvem e a validação DNS do certificado de lá não conclui.
resource "aws_route53_record" "homologacao_delegation" {
  zone_id = aws_route53_zone.public.zone_id
  name    = "${var.homologacao_subdomain}.${var.domain_name}"
  type    = "NS"
  ttl     = 172800
  records = var.homologacao_name_servers
}
