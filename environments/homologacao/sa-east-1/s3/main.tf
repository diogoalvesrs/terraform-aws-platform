data "aws_caller_identity" "current" {}

locals {
  bucket_name = "acme-homologacao-orders-api-documents"
  account_id  = data.aws_caller_identity.current.account_id

  # Role IRSA do orders-api, criada na stack eks. Aplique a stack eks antes
  # desta: a bucket policy falha se o principal ainda nao existir.
  orders_api_role_arn = "arn:aws:iam::${local.account_id}:role/acme-homologacao-orders-api-irsa"
}

# Bucket policy:
#   * orders-api (IRSA): leitura, escrita e remocao de objetos
#   * qualquer acesso sem TLS: negado
data "aws_iam_policy_document" "bucket_policy" {
  statement {
    sid    = "AllowOrdersApiReadWrite"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = [local.orders_api_role_arn]
    }

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]

    resources = [
      "arn:aws:s3:::${local.bucket_name}",
      "arn:aws:s3:::${local.bucket_name}/*",
    ]
  }

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    resources = [
      "arn:aws:s3:::${local.bucket_name}",
      "arn:aws:s3:::${local.bucket_name}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

module "orders_api_documents" {
  source = "../../../../modules/s3"

  bucket_name          = local.bucket_name
  environment          = var.environment
  versioning_enabled   = var.versioning_enabled
  encryption_algorithm = "AES256"

  lifecycle_rules = [
    {
      id              = "tiering-and-expiration"
      enabled         = true
      expiration_days = var.expiration_days
      transitions = [
        { days = 30, storage_class = "STANDARD_IA" },
        { days = 90, storage_class = "GLACIER_IR" },
      ]
    }
  ]

  bucket_policy = data.aws_iam_policy_document.bucket_policy.json

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
