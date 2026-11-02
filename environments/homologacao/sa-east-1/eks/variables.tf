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
  default     = "platform-team"
}

variable "finops_env" {
  description = "Ambiente normalizado para as tags FinOps."
  type        = string
  default     = "homologacao"
}

variable "finops_cost_center" {
  description = "Centro de custo para as tags FinOps."
  type        = string
  default     = "platform"
}

variable "sso_access_role_arn" {
  description = "ARN da role do SSO com acesso de administrador ao cluster. Opcional: se null, procura a role do permission set PlatformOperator e, se nao houver, nao cria a access entry."
  type        = string
  default     = null
}

variable "system_node_group" {
  description = "Dimensionamento do node group de sistema."
  type = object({
    min_size     = number
    max_size     = number
    desired_size = number
  })
  default = {
    min_size     = 1
    max_size     = 2
    desired_size = 1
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
    min_size     = 1
    max_size     = 4
    desired_size = 1
  }
}
