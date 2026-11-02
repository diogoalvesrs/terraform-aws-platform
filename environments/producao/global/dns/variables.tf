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

variable "homologacao_subdomain" {
  description = "Subdomínio delegado à conta de homologação."
  type        = string
  default     = "hml"
}

# Vem do output name_servers da stack homologacao/global/dns. Os valores padrão
# são fictícios: substitua pelos reais antes do apply.
variable "homologacao_name_servers" {
  description = "Name servers da zona de homologação (output name_servers da stack homologacao/global/dns)."
  type        = list(string)
  default = [
    "ns-0000.awsdns-00.com.",
    "ns-0001.awsdns-01.net.",
    "ns-0002.awsdns-02.org.",
    "ns-0003.awsdns-03.co.uk.",
  ]

  validation {
    condition     = length(var.homologacao_name_servers) > 0
    error_message = "Informe ao menos um name server da zona de homologação."
  }
}
