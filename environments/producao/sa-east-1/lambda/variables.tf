variable "aws_region" {
  description = "Regiao principal do ambiente."
  type        = string
  default     = "sa-east-1"
}

variable "environment" {
  description = "Nome do ambiente (producao ou homologacao)."
  type        = string
  default     = "producao"

  validation {
    condition     = contains(["producao", "homologacao"], var.environment)
    error_message = "environment deve ser producao ou homologacao."
  }
}

variable "terraform_role_arn" {
  description = "Role assumida pelo Terraform na conta do ambiente."
  type        = string
  default     = "arn:aws:iam::111111111111:role/acme-terraform-execution"
}

variable "finops_owner" {
  description = "Grupo dono dos recursos (tag FinOps)."
  type        = string
  default     = "platform-team"
}

variable "finops_env" {
  description = "Ambiente normalizado para as tags FinOps."
  type        = string
  default     = "producao"
}

variable "finops_cost_center" {
  description = "Centro de custo para as tags FinOps."
  type        = string
  default     = "platform"
}

variable "memory_size" {
  description = "Memoria da funcao em MB."
  type        = number
  default     = 256
}

variable "log_retention_days" {
  description = "Retencao (dias) dos logs da funcao no CloudWatch."
  type        = number
  default     = 90
}

variable "log_level" {
  description = "Nivel de log da funcao."
  type        = string
  default     = "INFO"
}

variable "errors_alarm_threshold" {
  description = "Quantidade de erros em 5 minutos acima da qual o alarme dispara (0 alerta no primeiro erro)."
  type        = number
  default     = 0
}
