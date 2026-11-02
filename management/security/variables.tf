variable "organization_id" {
  description = "ID da organização (saída organization_id da stack management/organizations). Valor fictício."
  type        = string
  default     = "o-exampleorgid"
}

variable "log_retention_days" {
  description = "Dias até apagar os logs atuais do CloudTrail no bucket (1 ano de trilha de auditoria)."
  type        = number
  default     = 365

  validation {
    condition     = var.log_retention_days >= 1
    error_message = "Informe pelo menos 1 dia de retenção."
  }
}
