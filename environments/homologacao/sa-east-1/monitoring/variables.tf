variable "environment" {
  description = "Nome do ambiente (usado no prefixo dos recursos)."
  type        = string
  default     = "homologacao"
}

variable "alert_email" {
  description = "E-mail que recebe os alertas (a inscrição precisa ser confirmada pelo link enviado)."
  type        = string
  default     = "platform-team"
}

variable "log_retention_days" {
  description = "Dias de retenção do log group da aplicação."
  type        = number
  default     = 7
}
