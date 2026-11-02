variable "environment" {
  description = "Nome do ambiente (usado no prefixo dos recursos)."
  type        = string
  default     = "homologacao"
}

variable "blocked_ip_addresses" {
  description = "Endereços (CIDR) bloqueados pela web ACL. Os valores padrão são faixas de documentação (RFC 5737)."
  type        = list(string)
  default     = ["203.0.113.0/24", "198.51.100.0/24"]
}

variable "blocklist_action" {
  description = "Ação da regra de IP bloqueado: count (só mede, bom para validar) ou block."
  type        = string
  default     = "count"

  validation {
    condition     = contains(["count", "block"], var.blocklist_action)
    error_message = "blocklist_action deve ser count ou block."
  }
}

variable "load_balancer_arn" {
  description = "ARN do Application Load Balancer protegido pela web ACL. Vazio não cria nenhum recurso da stack (web ACL, IP set, logs e associação)."
  type        = string
  default     = ""
}

variable "log_retention_days" {
  description = "Dias de retenção dos logs do WAF."
  type        = number
  default     = 7
}
