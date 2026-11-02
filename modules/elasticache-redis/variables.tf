variable "redis_name" {
  type        = string
  description = "Nome (cluster_id) do cluster Redis."
}

variable "redis_node_type" {
  type        = string
  description = "Tipo de nó do cluster."
  default     = "cache.t4g.micro"
}

variable "num_cache_nodes" {
  type        = number
  description = "Quantidade de nós (Redis sem cluster mode usa 1)."
  default     = 1
}

variable "redis_parameter_group_name" {
  type        = string
  description = "Parameter group associado ao cluster."
  default     = "default.redis7"
}

variable "redis_engine_version" {
  type        = string
  description = "Versão do engine Redis."
  default     = "7.1"
}

variable "redis_port" {
  type        = number
  description = "Porta em que o Redis aceita conexões."
  default     = 6379
}

variable "redis_subnet_group" {
  type        = string
  description = "Nome do subnet group do ElastiCache (subnets privadas)."
}

variable "vpc_id" {
  type        = string
  description = "VPC onde o security group é criado."
}

variable "allowed_cidr_blocks" {
  type        = list(string)
  description = "CIDRs com acesso à porta do Redis."

  validation {
    condition     = alltrue([for c in var.allowed_cidr_blocks : can(cidrhost(c, 0))])
    error_message = "allowed_cidr_blocks precisa conter apenas CIDRs válidos."
  }
}

variable "additional_ingress_rules" {
  type = list(object({
    cidr_blocks = list(string)
    description = string
  }))
  description = "Regras de entrada extras na porta do Redis, cada uma com a própria descrição (ex.: separar o CIDR de uma VPN)."
  default     = []
}

variable "snapshot_retention_limit" {
  type        = number
  description = "Dias de retenção de snapshots automáticos (0 desliga)."
  default     = 0
}

variable "maintenance_window" {
  type        = string
  description = "Janela semanal de manutenção (formato ddd:hh24:mi-ddd:hh24:mi, UTC). Null deixa a AWS escolher."
  default     = null
}

variable "environment" {
  type        = string
  description = "Nome do ambiente (ex.: producao, homologacao). Em produção os alarmes ligam automaticamente."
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
  description = "Serviço (tag Service). Se vazio, usa redis_name."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Se vazio, usa redis_name."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter)."
  default     = ""
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais."
  default     = {}
}

# ---------------------------------------------------------------------------
# Alarmes do CloudWatch
# ---------------------------------------------------------------------------
variable "enable_cloudwatch_alarms" {
  type        = bool
  description = "Chave geral dos alarmes (false desliga mesmo em produção)."
  default     = true
}

variable "cloudwatch_alarm_enabled" {
  type        = bool
  description = "Força ligar ou desligar os alarmes independentemente do ambiente. Null segue a detecção de produção."
  default     = null
}

variable "sns_topic_arn" {
  type        = string
  description = "Tópico SNS que recebe os alarmes (obrigatório para os alarmes serem criados)."
  default     = ""
}

variable "cpu_threshold" {
  type        = number
  description = "Limite de CPU (%) do alarme."
  default     = 80
}

variable "memory_usage_threshold" {
  type        = number
  description = "Limite de uso de memória (%) do alarme."
  default     = 90
}

variable "current_connections_threshold" {
  type        = number
  description = "Limite de conexões simultâneas do alarme (padrão pensado para cache.t4g.micro)."
  default     = 50
}
