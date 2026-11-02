variable "account_id" {
  description = "ID da conta AWS onde o bucket de state será criado."
  type        = string
  default     = "111111111111"

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id deve ter 12 dígitos."
  }
}

variable "environment" {
  description = "Nome do ambiente da conta (producao, homologacao, management)."
  type        = string
  default     = "producao"
}

variable "region" {
  description = "Região do bucket de state."
  type        = string
  default     = "sa-east-1"
}

variable "noncurrent_version_expiration_days" {
  description = "Dias até apagar versões antigas dos arquivos de state."
  type        = number
  default     = 90
}
