variable "environment" {
  type        = string
  description = "Nome do ambiente (ex.: producao, homologacao). Também é o nome do stage."
}

variable "app_name" {
  type        = string
  description = "Nome da aplicação. A API fica com o nome <environment>-<app_name>."
}

variable "description" {
  type        = string
  description = "Descrição da API REST."
  default     = null
}

variable "lambda_arn_integration" {
  type        = string
  description = "ARN da Lambda de backend usada por todos os endpoints."

  validation {
    condition     = can(regex("^arn:aws:lambda:", var.lambda_arn_integration))
    error_message = "lambda_arn_integration precisa ser um ARN de Lambda."
  }
}

variable "function_name" {
  type        = string
  description = "Nome da função Lambda de backend (usado na permissão de invocação)."
}

variable "api_endpoints" {
  type        = map(any)
  description = "Mapa de paths para métodos. Cada método aceita { private = bool }; private = true exige API key no header x-api-key."
  default = {
    "/v1/example" = {
      "GET"  = { private = false }
      "POST" = { private = true }
    }
  }
}

variable "endpoint_type" {
  type        = string
  description = "Tipo de endpoint da API REST: EDGE, REGIONAL ou PRIVATE."
  default     = "EDGE"

  validation {
    condition     = contains(["EDGE", "REGIONAL", "PRIVATE"], var.endpoint_type)
    error_message = "endpoint_type deve ser EDGE, REGIONAL ou PRIVATE."
  }
}

variable "disable_execute_api_endpoint" {
  type        = bool
  description = "Desabilita o endpoint padrão execute-api (útil quando só o domínio customizado deve responder)."
  default     = false
}

variable "cors_allow_origin" {
  type        = string
  description = "Valor do header Access-Control-Allow-Origin na resposta OPTIONS."
  default     = "*"
}

variable "cors_allow_methods" {
  type        = string
  description = "Valor do header Access-Control-Allow-Methods na resposta OPTIONS."
  default     = "OPTIONS,GET,POST"
}

variable "cors_allow_headers" {
  type        = string
  description = "Valor do header Access-Control-Allow-Headers na resposta OPTIONS."
  default     = "Content-Type,X-Amz-Date,Authorization,X-Api-Key,X-Amz-Security-Token,X-Amz-User-Agent,X-Amzn-Trace-Id"
}

variable "throttle_settings" {
  type = object({
    burst_limit = number
    rate_limit  = number
  })
  description = "Throttling opcional do usage plan. Null mantém o limite da conta."
  default     = null
}

variable "domain_name" {
  type        = string
  description = "(Opcional) Domínio customizado da API. Vazio não cria domínio."
  default     = ""
}

variable "certificate_arn" {
  type        = string
  description = "(Opcional) ARN do certificado ACM regional, obrigatório quando domain_name for informado."
  default     = ""
}

variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner)."
  default     = ""
}

variable "finops_env" {
  type        = string
  description = "Ambiente normalizado (tag Environment). Se vazio, deriva de environment."
  default     = ""
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). Se vazio, usa app_name."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Se vazio, usa app_name."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter)."
  default     = ""
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais, mescladas por cima das tags padrão."
  default     = {}
}
