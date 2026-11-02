variable "aws_region" {
  description = "Regiao principal do ambiente."
  type        = string
  default     = "sa-east-1"
}

variable "environment" {
  description = "Nome do ambiente (producao ou homologacao)."
  type        = string
  default     = "homologacao"

  validation {
    condition     = contains(["producao", "homologacao"], var.environment)
    error_message = "environment deve ser producao ou homologacao."
  }
}

variable "terraform_role_arn" {
  description = "Role assumida pelo Terraform na conta do ambiente."
  type        = string
  default     = "arn:aws:iam::222222222222:role/acme-terraform-execution"
}

variable "finops_owner" {
  description = "Grupo dono dos recursos (tag FinOps)."
  type        = string
  default     = "platform-team@example.com"
}

variable "finops_env" {
  description = "Ambiente normalizado para as tags FinOps."
  type        = string
  default     = "homolog"
}

variable "finops_cost_center" {
  description = "Centro de custo para as tags FinOps."
  type        = string
  default     = "platform"
}

variable "node_type" {
  description = "Tipo dos nos do cache."
  type        = string
  default     = "cache.t4g.micro"
}

variable "num_cache_nodes" {
  description = "Quantidade de nos (primario mais replicas)."
  type        = number
  default     = 1
}

variable "multi_az_enabled" {
  description = "Distribui as replicas entre AZs com failover automatico."
  type        = bool
  default     = false
}
