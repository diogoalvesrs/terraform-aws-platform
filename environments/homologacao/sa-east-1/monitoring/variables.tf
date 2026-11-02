variable "environment" {
  description = "Nome do ambiente (usado no prefixo dos recursos)."
  type        = string
  default     = "homologacao"
}

variable "alert_email" {
  description = "E-mail que recebe os alertas (a inscrição precisa ser confirmada pelo link enviado)."
  type        = string
  default     = "platform-team@example.com"
}

variable "db_instance_identifier" {
  description = "Identificador da instância RDS monitorada pelo alarme de CPU."
  type        = string
  default     = "acme-homologacao-orders-api"
}

variable "cpu_threshold_percent" {
  description = "Limite de CPU (%) que dispara o alarme."
  type        = number
  default     = 80

  validation {
    condition     = var.cpu_threshold_percent > 0 && var.cpu_threshold_percent <= 100
    error_message = "cpu_threshold_percent deve estar entre 1 e 100."
  }
}

variable "log_retention_days" {
  description = "Dias de retenção do log group da aplicação."
  type        = number
  default     = 30
}
