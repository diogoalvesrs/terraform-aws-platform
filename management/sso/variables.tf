variable "target_accounts" {
  description = "Contas que recebem o permission set, por ambiente."
  type        = map(string)
  default = {
    producao    = "111111111111"
    homologacao = "222222222222"
  }

  validation {
    condition     = alltrue([for id in values(var.target_accounts) : can(regex("^[0-9]{12}$", id))])
    error_message = "Cada conta precisa ser um ID de 12 dígitos."
  }
}

variable "session_duration" {
  description = "Duração da sessão do permission set (formato ISO 8601)."
  type        = string
  default     = "PT8H"
}
