variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner). Se vazio, usa platform-team."
  default     = ""
}

variable "finops_env" {
  type        = string
  description = "Ambiente já normalizado (tag Environment). Se vazio, deriva de raw_environment."
  default     = ""
}

variable "raw_environment" {
  type        = string
  description = "Valor de ambiente do módulo chamador (var.environment, var.app_local etc.), normalizado via env_synonyms quando finops_env não for informado."
  default     = ""
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). Se vazio, usa identifier."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Se vazio, usa identifier."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter). Se vazio, deriva de finops_owner."
  default     = ""
}

variable "identifier" {
  type        = string
  description = "Identificador do recurso, usado como fallback de finops_service e finops_workload."
  default     = ""
}

variable "repository" {
  type        = string
  description = "Repositório que gerencia o recurso (tag Repository)."
  default     = "terraform-aws-platform"

  validation {
    condition     = length(var.repository) > 0
    error_message = "repository não pode ser vazio."
  }
}
