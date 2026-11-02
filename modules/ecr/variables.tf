variable "repository_name" {
  type        = string
  description = "Nome do repositório ECR."
}

variable "environment" {
  type        = string
  description = "Nome do ambiente (ex.: producao, homologacao)."
}

variable "image_tag_mutability" {
  type        = string
  description = "Mutabilidade das tags de imagem: MUTABLE ou IMMUTABLE."
  default     = "MUTABLE"

  validation {
    condition     = contains(["MUTABLE", "IMMUTABLE"], var.image_tag_mutability)
    error_message = "image_tag_mutability deve ser MUTABLE ou IMMUTABLE."
  }
}

variable "scan_on_push" {
  type        = bool
  description = "Faz varredura de vulnerabilidades a cada push."
  default     = true
}

variable "force_delete" {
  type        = bool
  description = "Permite apagar o repositório mesmo com imagens."
  default     = false
}

variable "encryption_type" {
  type        = string
  description = "Tipo de criptografia: AES256 ou KMS."
  default     = "AES256"

  validation {
    condition     = contains(["AES256", "KMS"], var.encryption_type)
    error_message = "encryption_type deve ser AES256 ou KMS."
  }
}

variable "kms_key_arn" {
  type        = string
  description = "ARN da chave KMS. Usado quando encryption_type = KMS (null usa a chave gerenciada aws/ecr)."
  default     = null
}

variable "lifecycle_policy_rules" {
  type = list(object({
    rulePriority = number
    description  = string
    selection = object({
      tagStatus     = string
      tagPrefixList = list(string)
      countType     = string
      countNumber   = number
    })
    action = object({
      type = string
    })
  }))
  description = "Regras da lifecycle policy do repositório (formato nativo do ECR)."
  default     = []
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais."
  default     = {}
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
  description = "Serviço (tag Service). Se vazio, usa repository_name."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Se vazio, usa repository_name."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter)."
  default     = ""
}

variable "repository_policy" {
  type        = string
  description = "(Opcional) Policy de recurso do repositório em JSON (ex.: negar acesso fora dos VPC endpoints). Null não cria policy."
  default     = null
}
