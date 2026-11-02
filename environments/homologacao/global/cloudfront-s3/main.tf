# Relação com a VPC: nenhuma. O CloudFront é global e lê o bucket como serviço
# da AWS (Origin Access Control), fora da VPC. Não aplique aqui o perímetro
# aws:SourceVpce dos outros buckets: o CloudFront perderia o acesso.

# Assets estaticos servidos pelo CloudFront a partir de um bucket S3 privado
# (acesso apenas via Origin Access Control). O certificado e emitido em
# us-east-1 e validado por DNS no Route 53.
locals {
  bucket_name = "acme-homologacao-static-assets"
  domain_name = "static.hml.example.com"
}

data "aws_route53_zone" "this" {
  name         = "hml.example.com"
  private_zone = false
}

################################################################################
# Certificado ACM (us-east-1)
################################################################################
resource "aws_acm_certificate" "this" {
  provider = aws.us_east_1

  domain_name       = local.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "certificate_validation" {
  for_each = {
    for dvo in aws_acm_certificate.this.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  }

  zone_id         = data.aws_route53_zone.this.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "this" {
  provider = aws.us_east_1

  certificate_arn         = aws_acm_certificate.this.arn
  validation_record_fqdns = [for record in aws_route53_record.certificate_validation : record.fqdn]
}

################################################################################
# Bucket policy: leitura apenas pela distribuicao e negacao de acesso sem TLS.
# {bucket_arn} e {cloudfront_arn} sao substituidos pelo modulo.
################################################################################
data "aws_iam_policy_document" "bucket_policy" {
  statement {
    sid     = "AllowCloudFrontServicePrincipalReadOnly"
    effect  = "Allow"
    actions = ["s3:GetObject"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    resources = ["{bucket_arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = ["{cloudfront_arn}"]
    }
  }

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    resources = ["{bucket_arn}", "{bucket_arn}/*"]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

################################################################################
# Bucket + distribuicao
################################################################################
module "static_assets" {
  source = "../../../../modules/cloudfront-s3"

  bucket_name          = local.bucket_name
  environment          = var.environment
  versioning_enabled   = var.versioning_enabled
  encryption_algorithm = "AES256"

  # Sem camadas de arquivamento do Intelligent-Tiering: objeto arquivado exige
  # restore e o GET do CloudFront falha (403). Versões antigas expiram em 90 dias.
  intelligent_tiering_enabled        = false
  noncurrent_version_expiration_days = 90

  bucket_policy = data.aws_iam_policy_document.bucket_policy.json

  domain_names           = [local.domain_name]
  comment                = "Assets estaticos (homologacao)"
  price_class            = var.price_class
  default_root_object    = ""
  viewer_protocol_policy = "redirect-to-https"
  acm_certificate_arn    = aws_acm_certificate_validation.this.certificate_arn

  response_headers_policy = {
    name = "acme-homologacao-static-assets-cors"
    cors_config = {
      access_control_allow_origins  = ["https://app.hml.example.com"]
      access_control_allow_headers  = ["*"]
      access_control_allow_methods  = ["GET", "HEAD", "OPTIONS"]
      access_control_expose_headers = ["Content-Length", "Content-Type", "ETag"]
      access_control_max_age_sec    = 3600
    }
    custom_headers_config = [
      {
        header   = "Cross-Origin-Resource-Policy"
        value    = "cross-origin"
        override = true
      }
    ]
  }

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "static-assets"
  finops_workload    = "frontend"
  finops_cost_center = var.finops_cost_center
}

################################################################################
# DNS
################################################################################
resource "aws_route53_record" "alias" {
  zone_id = data.aws_route53_zone.this.zone_id
  name    = local.domain_name
  type    = "A"

  alias {
    name                   = module.static_assets.cloudfront_distribution_domain_name
    zone_id                = "Z2FDTNDATAQYW2" # Hosted zone fixa de todas as distribuicoes CloudFront
    evaluate_target_health = false
  }
}
