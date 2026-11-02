provider "aws" {
  region = "sa-east-1"
}

locals {
  bucket_name = "acme-producao-orders-api-exports"
}

module "exports_bucket" {
  source = "../../"

  bucket_name = local.bucket_name
  environment = "producao"

  versioning_enabled   = true
  encryption_algorithm = "AES256"

  lifecycle_rules = [
    {
      id              = "transition-and-expire"
      enabled         = true
      expiration_days = 365
      transitions = [
        { days = 30, storage_class = "STANDARD_IA" },
        { days = 90, storage_class = "GLACIER_IR" },
      ]
    }
  ]

  # Recusa qualquer acesso sem TLS
  bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          "arn:aws:s3:::${local.bucket_name}",
          "arn:aws:s3:::${local.bucket_name}/*",
        ]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      }
    ]
  })

  finops_service = "orders-api"
}

output "bucket_arn" {
  value = module.exports_bucket.bucket_arn
}
