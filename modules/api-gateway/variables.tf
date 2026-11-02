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
  description = "Mapa de paths para métodos. Cada método aceita { private = bool }; private = true exige autorização AWS_IAM (requisição assinada com SigV4 por principal com execute-api:Invoke)."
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

variable "vpc_endpoint_ids" {
  type        = list(string)
  description = "VPC endpoints execute-api associados à API (só com endpoint_type = PRIVATE)."
  default     = []
}

variable "resource_policy" {
  type        = string
  description = "(Opcional) Resource policy da API em JSON. Obrigatória para PRIVATE (ex.: liberar só o VPC endpoint com aws:SourceVpce); em REGIONAL, serve para restringir a origem (ex.: aws:SourceIp com o IP do NAT)."
  default     = null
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
  description = "Throttling aplicado a todos os métodos do stage (aws_api_gateway_method_settings). Null mantém o limite da conta."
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

variable "access_log_retention_days" {
  type        = number
  description = "Retenção (dias) do log group de access logs do stage. Use um valor aceito pelo CloudWatch Logs (ex.: 7, 30, 90)."
  default     = 90

  validation {
    condition     = var.access_log_retention_days >= 1
    error_message = "access_log_retention_days deve ser pelo menos 1."
  }
}

variable "alarm_sns_topic_arn" {
  type        = string
  description = "ARN do tópico SNS que recebe os alarmes de 5XX e latência p99. Vazio não cria alarmes."
  default     = ""
}

variable "alarm_5xx_threshold" {
  type        = number
  description = "Quantidade de respostas 5XX em 5 minutos que dispara o alarme (2 períodos seguidos)."
  default     = 5
}

variable "alarm_latency_p99_ms" {
  type        = number
  description = "Latência p99 (ms) que dispara o alarme (3 períodos de 5 minutos seguidos)."
  default     = 2000
}
