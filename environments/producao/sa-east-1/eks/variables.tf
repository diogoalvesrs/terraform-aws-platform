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

variable "log_retention_days" {
  description = "Retencao (dias) dos logs do control plane (audit e authenticator) no CloudWatch."
  type        = number
  default     = 90

  validation {
    condition     = var.log_retention_days >= 1
    error_message = "Informe pelo menos 1 dia de retencao."
  }
}

variable "sso_access_role_arn" {
  description = "ARN da role do SSO com acesso de administrador ao cluster. Opcional: se null, procura a role do permission set PlatformOperator e, se nao houver, nao cria a access entry."
  type        = string
  default     = null
}

variable "system_node_group" {
  description = "Dimensionamento do node group system (ON_DEMAND, addons e controller do Karpenter). As aplicações rodam nos nós do Karpenter."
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

variable "shared_network_cidr" {
  description = "CIDR da rede compartilhada (peering), de onde o Atlantis, a CI e a VPN acessam a API privada do cluster."
  type        = string
  default     = "10.0.0.0/16"
}
