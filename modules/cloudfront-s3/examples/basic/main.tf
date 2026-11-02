provider "aws" {
  region = "sa-east-1"
}

module "static_site" {
  source = "../../"

  bucket_name  = "acme-producao-notifications-web"
  environment  = "producao"
  finops_owner = "platform-team"

  versioning_enabled   = true
  encryption_algorithm = "AES256"

  intelligent_tiering_enabled = true
  intelligent_tiering_config = [
    {
      access_tier = "ARCHIVE_ACCESS"
      days        = 90
    }
  ]

  domain_names = ["notifications.example.com"]
  comment      = "Front-end estático do serviço notifications"
  price_class  = "PriceClass_100"

  # Certificado do CloudFront sempre em us-east-1.
  acm_certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/11111111-2222-3333-4444-555555555555"

  response_headers_policy = {
    name = "acme-producao-notifications-web-headers"
    cors_config = {
      access_control_allow_origins = ["https://example.com"]
    }
  }
}

output "distribution_domain_name" {
  value = module.static_site.cloudfront_distribution_domain_name
}
