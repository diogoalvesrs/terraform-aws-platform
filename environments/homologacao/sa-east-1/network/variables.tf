variable "environment" {
  description = "Nome do ambiente (usado no prefixo dos recursos)."
  type        = string
  default     = "homologacao"
}

variable "vpc_cidr" {
  description = "Bloco CIDR da VPC do ambiente."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr precisa ser um CIDR IPv4 válido."
  }
}

variable "availability_zones" {
  description = "Zonas de disponibilidade usadas pelas subnets (uma subnet pública e uma privada por zona)."
  type        = list(string)
  default     = ["sa-east-1a", "sa-east-1b"]
}

variable "single_nat_gateway" {
  description = "true cria um único NAT Gateway (mais barato, indicado para homologação); false cria um NAT por zona (alta disponibilidade)."
  type        = bool
  default     = true
}

variable "shared_vpc_id" {
  description = "ID da VPC da rede compartilhada (10.0.0.0/16) que recebe o peering. Valor fictício: substitua pelo ID real."
  type        = string
  default     = "vpc-00000000000000000"
}

variable "shared_vpc_owner_id" {
  description = "ID da conta dona da VPC compartilhada."
  type        = string
  default     = "000000000000"
}

variable "shared_vpc_cidr" {
  description = "CIDR da rede compartilhada, roteado pelo peering."
  type        = string
  default     = "10.0.0.0/16"
}
