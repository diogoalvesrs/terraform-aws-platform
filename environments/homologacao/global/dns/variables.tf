variable "environment" {
  description = "Nome do ambiente."
  type        = string
  default     = "homologacao"
}

variable "domain_name" {
  description = "Domínio da hosted zone pública do ambiente."
  type        = string
  default     = "hml.example.com"
}
