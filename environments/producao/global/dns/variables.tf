variable "environment" {
  description = "Nome do ambiente."
  type        = string
  default     = "producao"
}

variable "domain_name" {
  description = "Domínio da hosted zone pública do ambiente."
  type        = string
  default     = "example.com"
}
