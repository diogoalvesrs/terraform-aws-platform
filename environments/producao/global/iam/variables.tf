variable "environment" {
  description = "Nome do ambiente."
  type        = string
  default     = "producao"
}

variable "app_region" {
  description = "Região onde a aplicação roda (escopo das permissões)."
  type        = string
  default     = "sa-east-1"
}

variable "github_repository" {
  description = "Repositório (org/nome) autorizado a assumir a role de deploy."
  type        = string
  default     = "acme/orders-api"
}

variable "github_subject_patterns" {
  description = "Padrões do claim sub aceitos no trust da role de deploy. Restrinja a branch ou environment do GitHub."
  type        = list(string)
  default     = ["repo:acme/orders-api:environment:producao"]
}
