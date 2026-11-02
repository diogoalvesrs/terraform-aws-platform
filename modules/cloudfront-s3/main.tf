module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.bucket_name
}

locals {
  tags = merge(
    { Name = var.bucket_name },
    module.finops_tags.tags,
    var.tags
  )
}

# ---------------------------------------------------------------------------
# Bucket S3 de origem (privado, acessado só pelo CloudFront via OAC)
# ---------------------------------------------------------------------------
resource "aws_s3_bucket" "this" {
  bucket = var.bucket_name

  tags = local.tags
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = var.versioning_enabled ? "Enabled" : "Disabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = var.encryption_algorithm
    }
  }
}

# Versões não correntes (deploys anteriores dos assets) expiram depois de
# noncurrent_version_expiration_days. Sem a regra, cada deploy deixaria a
# versão anterior de todos os arquivos cobrando armazenamento para sempre.
resource "aws_s3_bucket_lifecycle_configuration" "this" {
  count  = var.versioning_enabled && var.noncurrent_version_expiration_days != null ? 1 : 0
  bucket = aws_s3_bucket.this.id

  rule {
    id     = "noncurrent-version-expiration"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_expiration_days
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}

# Atenção: objetos em ARCHIVE_ACCESS ou DEEP_ARCHIVE_ACCESS precisam de restore
# antes do GET, e o CloudFront recebe 403 (InvalidObjectState). Em bucket de
# origem do CloudFront, mantenha intelligent_tiering_enabled = false.
resource "aws_s3_bucket_intelligent_tiering_configuration" "this" {
  count  = var.intelligent_tiering_enabled ? 1 : 0
  bucket = aws_s3_bucket.this.id
  name   = var.intelligent_tiering_name

  dynamic "tiering" {
    for_each = var.intelligent_tiering_config
    content {
      access_tier = tiering.value.access_tier
      days        = tiering.value.days
    }
  }
}

# ---------------------------------------------------------------------------
# CloudFront com Origin Access Control (OAC)
# ---------------------------------------------------------------------------
resource "aws_cloudfront_origin_access_control" "this" {
  name                              = var.bucket_name
  description                       = "Origin Access Control for ${var.bucket_name}"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# A policy aceita os marcadores {bucket_arn} e {cloudfront_arn}, substituídos aqui.
resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id

  policy = replace(
    replace(var.bucket_policy, "{bucket_arn}", aws_s3_bucket.this.arn),
    "{cloudfront_arn}",
    aws_cloudfront_distribution.this.arn
  )

  depends_on = [aws_s3_bucket_public_access_block.this]
}

resource "aws_cloudfront_distribution" "this" {
  aliases             = var.domain_names
  comment             = var.comment
  default_root_object = var.default_root_object
  enabled             = true
  http_version        = "http2"
  is_ipv6_enabled     = true
  price_class         = var.price_class
  retain_on_delete    = false
  wait_for_deployment = true
  web_acl_id          = var.web_acl_id

  default_cache_behavior {
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    target_origin_id           = aws_s3_bucket.this.id
    compress                   = true
    viewer_protocol_policy     = var.viewer_protocol_policy
    cache_policy_id            = var.cache_policy_id
    response_headers_policy_id = var.response_headers_policy != null ? aws_cloudfront_response_headers_policy.this[0].id : null
  }

  origin {
    domain_name              = aws_s3_bucket.this.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.this.id
    origin_id                = aws_s3_bucket.this.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
      locations        = []
    }
  }

  viewer_certificate {
    acm_certificate_arn      = var.acm_certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  # SPA: rotas desconhecidas (403 do S3 via OAC) devolvem o index.html.
  custom_error_response {
    error_code            = 403
    response_code         = 200
    response_page_path    = "/${var.default_root_object}"
    error_caching_min_ttl = 10
  }

  tags = local.tags
}

# ---------------------------------------------------------------------------
# Response headers policy (opcional): CORS, CSP e headers customizados
# ---------------------------------------------------------------------------
resource "aws_cloudfront_response_headers_policy" "this" {
  count = var.response_headers_policy != null ? 1 : 0

  name = var.response_headers_policy.name

  dynamic "cors_config" {
    for_each = var.response_headers_policy.cors_config != null ? [var.response_headers_policy.cors_config] : []
    content {
      origin_override                  = true
      access_control_allow_credentials = false
      access_control_max_age_sec       = cors_config.value.access_control_max_age_sec

      access_control_allow_origins {
        items = cors_config.value.access_control_allow_origins
      }

      access_control_allow_headers {
        items = cors_config.value.access_control_allow_headers
      }

      access_control_allow_methods {
        items = cors_config.value.access_control_allow_methods
      }

      dynamic "access_control_expose_headers" {
        for_each = cors_config.value.access_control_expose_headers != null ? [cors_config.value.access_control_expose_headers] : []
        content {
          items = access_control_expose_headers.value
        }
      }
    }
  }

  dynamic "security_headers_config" {
    for_each = var.response_headers_policy.security_headers_config != null ? [var.response_headers_policy.security_headers_config] : []
    content {
      dynamic "content_security_policy" {
        for_each = security_headers_config.value.content_security_policy != null ? [security_headers_config.value.content_security_policy] : []
        content {
          content_security_policy = content_security_policy.value.content_security_policy
          override                = content_security_policy.value.override
        }
      }
    }
  }

  dynamic "custom_headers_config" {
    for_each = var.response_headers_policy.custom_headers_config != null ? [var.response_headers_policy.custom_headers_config] : []
    content {
      dynamic "items" {
        for_each = custom_headers_config.value
        content {
          header   = items.value.header
          value    = items.value.value
          override = items.value.override
        }
      }
    }
  }
}
