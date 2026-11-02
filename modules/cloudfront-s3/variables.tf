variable "bucket_name" {
  description = "Nome do bucket S3 de origem."
  type        = string
}

variable "environment" {
  description = "Nome do ambiente (ex.: producao, homologacao)."
  type        = string
}

variable "tags" {
  description = "Tags adicionais aplicadas a todos os recursos."
  type        = map(string)
  default     = {}
}

variable "versioning_enabled" {
  description = "Habilita versionamento no bucket."
  type        = bool
  default     = false
}

variable "encryption_algorithm" {
  description = "Algoritmo de criptografia em repouso do bucket: AES256 ou aws:kms."
  type        = string
  default     = "AES256"

  validation {
    condition     = contains(["AES256", "aws:kms"], var.encryption_algorithm)
    error_message = "encryption_algorithm deve ser AES256 ou aws:kms."
  }
}

variable "noncurrent_version_expiration_days" {
  description = "Dias até apagar versões não correntes (só com versioning_enabled). null desliga a regra."
  type        = number
  default     = 90

  validation {
    condition     = var.noncurrent_version_expiration_days == null || try(var.noncurrent_version_expiration_days >= 1, false)
    error_message = "noncurrent_version_expiration_days deve ser pelo menos 1 (ou null)."
  }
}

variable "intelligent_tiering_enabled" {
  description = "Habilita as camadas de arquivamento do Intelligent Tiering. Não use em bucket servido pelo CloudFront: objetos arquivados exigem restore e o GET falha."
  type        = bool
  default     = false
}

variable "intelligent_tiering_name" {
  description = "Nome da configuração de Intelligent Tiering."
  type        = string
  default     = "EntireBucket"
}

variable "intelligent_tiering_config" {
  description = "Camadas de arquivamento do Intelligent Tiering (ARCHIVE_ACCESS ou DEEP_ARCHIVE_ACCESS e dias). Quebram o GET do CloudFront; veja intelligent_tiering_enabled."
  type = list(object({
    access_tier = string
    days        = number
  }))
  default = []
}

variable "domain_names" {
  description = "Domínios alternativos (CNAMEs) da distribuição."
  type        = list(string)
  default     = []
}

variable "comment" {
  description = "Comentário da distribuição CloudFront."
  type        = string
  default     = ""
}

variable "default_root_object" {
  description = "Objeto raiz padrão (também usado como página de fallback do SPA)."
  type        = string
  default     = "index.html"
}

variable "price_class" {
  description = "Price class da distribuição: PriceClass_100, PriceClass_200 ou PriceClass_All."
  type        = string
  default     = "PriceClass_100"

  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.price_class)
    error_message = "price_class deve ser PriceClass_100, PriceClass_200 ou PriceClass_All."
  }
}

variable "cache_policy_id" {
  description = "ID da cache policy. Padrão: política gerenciada CachingOptimized da AWS."
  type        = string
  default     = "658327ea-f89d-4fab-a63d-7e88639e58f6"
}

variable "acm_certificate_arn" {
  description = "ARN do certificado ACM (precisa estar em us-east-1, exigência do CloudFront)."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:acm:us-east-1:", var.acm_certificate_arn))
    error_message = "O certificado do CloudFront precisa estar em us-east-1."
  }
}

variable "web_acl_id" {
  description = "(Opcional) ARN do Web ACL (WAFv2, escopo CLOUDFRONT) associado à distribuição."
  type        = string
  default     = null
}

variable "bucket_policy" {
  type        = string
  description = "Policy do bucket em JSON. Use {bucket_arn} e {cloudfront_arn} como marcadores substituídos pelo módulo."
  default     = <<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowCloudFrontServicePrincipalReadOnly",
      "Effect": "Allow",
      "Principal": { "Service": "cloudfront.amazonaws.com" },
      "Action": ["s3:GetObject"],
      "Resource": "{bucket_arn}/*",
      "Condition": {
        "StringEquals": { "AWS:SourceArn": "{cloudfront_arn}" }
      }
    },
    {
      "Sid": "DenyInsecureTransport",
      "Effect": "Deny",
      "Principal": "*",
      "Action": "s3:*",
      "Resource": ["{bucket_arn}", "{bucket_arn}/*"],
      "Condition": {
        "Bool": { "aws:SecureTransport": "false" }
      }
    }
  ]
}
POLICY
}

variable "viewer_protocol_policy" {
  description = "Política de protocolo do viewer: allow-all, https-only ou redirect-to-https."
  type        = string
  default     = "redirect-to-https"

  validation {
    condition     = contains(["allow-all", "https-only", "redirect-to-https"], var.viewer_protocol_policy)
    error_message = "viewer_protocol_policy deve ser allow-all, https-only ou redirect-to-https."
  }
}

variable "response_headers_policy" {
  description = "Configuração opcional da response headers policy (CORS, CSP e headers customizados)."
  type = object({
    name = string
    cors_config = optional(object({
      access_control_allow_origins  = list(string)
      access_control_allow_headers  = optional(list(string), ["*"])
      access_control_allow_methods  = optional(list(string), ["GET", "HEAD", "OPTIONS"])
      access_control_expose_headers = optional(list(string))
      access_control_max_age_sec    = optional(number, 600)
    }))
    security_headers_config = optional(object({
      content_security_policy = optional(object({
        content_security_policy = string
        override                = bool
      }))
    }))
    custom_headers_config = optional(list(object({
      header   = string
      value    = string
      override = optional(bool, true)
    })))
  })
  default = null
}

variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner)."
  default     = ""
}

variable "finops_env" {
  type        = string
  description = "Ambiente normalizado (tag Environment). Se vazio, deriva de environment."
  default     = ""
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). Se vazio, usa bucket_name."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Se vazio, usa bucket_name."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter)."
  default     = ""
}
