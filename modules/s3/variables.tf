variable "bucket_name" {
  type        = string
  description = "Nome do bucket (globalmente único, ex.: acme-producao-orders-api-exports)."

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name deve ter de 3 a 63 caracteres: minúsculas, números, ponto e hífen."
  }
}

variable "environment" {
  type        = string
  description = "Ambiente (ex.: producao, homologacao)."
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais."
  default     = {}
}

variable "versioning_enabled" {
  type        = bool
  description = "Habilita versionamento de objetos."
  default     = false
}

variable "encryption_algorithm" {
  type        = string
  description = "Algoritmo de criptografia no servidor: AES256 ou aws:kms."
  default     = "AES256"

  validation {
    condition     = contains(["AES256", "aws:kms"], var.encryption_algorithm)
    error_message = "encryption_algorithm deve ser AES256 ou aws:kms."
  }
}

variable "lifecycle_rules" {
  type = list(object({
    id              = string
    enabled         = bool
    expiration_days = optional(number)
    transitions = optional(list(object({
      days          = number
      storage_class = string
    })), [])
  }))
  description = "Regras de lifecycle aplicadas ao bucket inteiro (transições de classe e expiração)."
  default     = []
}

variable "noncurrent_version_expiration_days" {
  type        = number
  description = "Dias até apagar versões não correntes (só com versioning_enabled). null desliga a regra."
  default     = 90

  validation {
    condition     = var.noncurrent_version_expiration_days == null || try(var.noncurrent_version_expiration_days >= 1, false)
    error_message = "noncurrent_version_expiration_days deve ser pelo menos 1 (ou null)."
  }
}

variable "intelligent_tiering_enabled" {
  type        = bool
  description = "Habilita a configuração de Intelligent-Tiering (camadas de arquivamento)."
  default     = false
}

variable "intelligent_tiering_name" {
  type        = string
  description = "Nome da configuração de Intelligent-Tiering."
  default     = "EntireBucket"
}

variable "intelligent_tiering_config" {
  type = list(object({
    access_tier = string
    days        = number
  }))
  description = "Camadas de Intelligent-Tiering (ARCHIVE_ACCESS a partir de 90 dias, DEEP_ARCHIVE_ACCESS a partir de 180)."
  default     = []
}

variable "bucket_policy" {
  type        = string
  description = "Bucket policy em JSON (opcional)."
  default     = null
}

# Tags padrão (repassadas ao módulo finops-tags)
variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner). Vazio usa platform-team."
  default     = ""
}

variable "finops_env" {
  type        = string
  description = "Ambiente já normalizado (tag Environment). Vazio deriva de environment."
  default     = ""
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). Vazio usa bucket_name."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Vazio usa bucket_name."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter). Vazio deriva de finops_owner."
  default     = ""
}
