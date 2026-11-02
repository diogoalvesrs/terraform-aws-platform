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
  default     = "platform-team@example.com"
}

variable "finops_env" {
  description = "Ambiente normalizado para as tags FinOps."
  type        = string
  default     = "production"
}

variable "finops_cost_center" {
  description = "Centro de custo para as tags FinOps."
  type        = string
  default     = "platform"
}

variable "instance_class" {
  description = "Classe da instancia RDS."
  type        = string
  default     = "db.t4g.medium"
}

variable "multi_az" {
  description = "Cria standby em outra AZ."
  type        = bool
  default     = true
}

variable "allocated_storage" {
  description = "Armazenamento inicial em GB."
  type        = number
  default     = 50
}

variable "max_allocated_storage" {
  description = "Limite do autoscaling de armazenamento em GB."
  type        = number
  default     = 200
}

variable "backup_retention_period" {
  description = "Dias de retencao dos backups automaticos."
  type        = number
  default     = 7
}

variable "deletion_protection" {
  description = "Impede a exclusao acidental da instancia."
  type        = bool
  default     = true
}

variable "skip_final_snapshot" {
  description = "Pula o snapshot final ao destruir a instancia."
  type        = bool
  default     = false
}

variable "performance_insights_enabled" {
  description = "Habilita Performance Insights."
  type        = bool
  default     = true
}
