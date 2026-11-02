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

variable "endpoint_public_access_cidrs" {
  description = "Faixas autorizadas no endpoint publico da API do cluster."
  type        = list(string)
  default     = ["203.0.113.0/24", "198.51.100.0/24"]
}

variable "log_retention_days" {
  description = "Retencao dos logs do control plane no CloudWatch."
  type        = number
  default     = 30
}

variable "system_node_group" {
  description = "Dimensionamento do node group de sistema."
  type = object({
    min_size     = number
    max_size     = number
    desired_size = number
  })
  default = {
    min_size     = 2
    max_size     = 3
    desired_size = 2
  }
}

variable "apps_node_group" {
  description = "Dimensionamento do node group de aplicacoes (SPOT)."
  type = object({
    min_size     = number
    max_size     = number
    desired_size = number
  })
  default = {
    min_size     = 2
    max_size     = 12
    desired_size = 2
  }
}
