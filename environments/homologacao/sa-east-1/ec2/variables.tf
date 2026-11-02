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

variable "instance_type" {
  description = "Tipo da instancia (ARM, Graviton)."
  type        = string
  default     = "t4g.micro"
}

variable "root_volume_size" {
  description = "Tamanho do disco raiz em GB."
  type        = number
  default     = 20
}
