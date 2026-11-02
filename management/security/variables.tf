variable "organization_id" {
  description = "ID da organização (saída organization_id da stack management/organizations). Valor fictício."
  type        = string
  default     = "o-exampleorgid"
}

variable "log_retention_days" {
  description = "Dias até apagar os logs do CloudTrail no bucket."
  type        = number
  default     = 730

  validation {
    condition     = var.log_retention_days >= 365
    error_message = "Mantenha pelo menos 365 dias de trilha de auditoria."
  }
}
