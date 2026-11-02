data "aws_caller_identity" "current" {}

locals {
  bucket_name = "acme-homologacao-orders-api-documents"
  account_id  = data.aws_caller_identity.current.account_id

  # Role IRSA do orders-api, criada na stack eks. Aplique a stack eks antes
  # desta: a bucket policy falha se o principal ainda nao existir.
  orders_api_role_arn = "arn:aws:iam::${local.account_id}:role/acme-homologacao-orders-api-irsa"

  # Endpoint de gateway do S3 no ambiente (gratuito). Sem endpoint de interface.
  vpc_endpoint_ids = [data.terraform_remote_state.network.outputs.gateway_endpoint_ids["s3"]]
}

# Bucket policy:
#   * orders-api (IRSA): leitura, escrita e remocao de objetos
#   * qualquer acesso sem TLS: negado
#   * qualquer acesso que não venha do endpoint de gateway do S3: negado, exceto
#     a role do Terraform (que roda fora da VPC)
#   * role do Terraform: só gestão do bucket; ler, gravar ou apagar objetos
#     (dados de documentos) é negado explicitamente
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
    sid    = "DenyTerraformObjectData"
    effect = "Deny"

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
      "s3:RestoreObject",
    ]

    resources = ["arn:aws:s3:::${local.bucket_name}/*"]

    condition {
      test     = "ArnEquals"
      variable = "aws:PrincipalArn"
      values   = [var.terraform_role_arn]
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

  statement {
    sid     = "DenyOutsideGatewayEndpoint"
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
      test     = "StringNotEquals"
      variable = "aws:SourceVpce"
      values   = local.vpc_endpoint_ids
    }

    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = [var.terraform_role_arn]
    }
  }
}

module "orders_api_documents" {
  source = "../../../../modules/s3"

  bucket_name          = local.bucket_name
  environment          = var.environment
  versioning_enabled   = var.versioning_enabled
  encryption_algorithm = "AES256"

  # Versionamento desligado em homologação; a regra só vale se for ligado.
  noncurrent_version_expiration_days = 7

  # Homologação: objetos expiram em 30 dias, sem transições de classe
  # (Standard-IA e Glacier IR cobram permanência mínima de 30 e 90 dias).
  lifecycle_rules = [
    {
      id              = "expiration"
      enabled         = true
      expiration_days = var.expiration_days
      transitions     = []
    }
  ]

  bucket_policy = data.aws_iam_policy_document.bucket_policy.json

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
