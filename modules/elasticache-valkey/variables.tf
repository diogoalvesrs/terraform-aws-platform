variable "valkey_name" {
  type        = string
  description = "Nome do replication group Valkey (ex.: acme-producao-orders-api-cache)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,39}$", var.valkey_name))
    error_message = "valkey_name deve começar com letra, ter até 40 caracteres e usar apenas minúsculas, números e hífen."
  }
}

variable "valkey_node_type" {
  type        = string
  description = "Tipo de nó (capacidade de CPU e memória)."
  default     = "cache.t4g.micro"
}

variable "multi_az_enabled" {
  type        = bool
  description = "Habilita Multi-AZ com failover automático (exige num_cache_nodes >= 2)."
  default     = false
}

variable "at_rest_encryption_enabled" {
  type        = bool
  description = "Habilita criptografia em repouso."
  default     = true
}

variable "transit_encryption_enabled" {
  type        = bool
  description = "Habilita criptografia em trânsito (TLS)."
  default     = true
}

variable "transit_encryption_mode" {
  type        = string
  description = "Modo de TLS: 'preferred' (aceita TLS e texto puro, útil na migração) ou 'required' (só TLS). Usado apenas quando transit_encryption_enabled = true."
  default     = "required"

  validation {
    condition     = contains(["preferred", "required"], var.transit_encryption_mode)
    error_message = "transit_encryption_mode deve ser 'preferred' ou 'required'."
  }
}

variable "auth_token" {
  type        = string
  description = "Senha AUTH do Valkey. Exige transit_encryption_enabled = true. Entre 16 e 128 caracteres imprimíveis. Passe por variável sensível ou random_password, nunca em texto no código."
  default     = null
  sensitive   = true

  validation {
    condition     = var.auth_token == null || (length(coalesce(var.auth_token, "x")) >= 16 && length(coalesce(var.auth_token, "x")) <= 128)
    error_message = "auth_token deve ter entre 16 e 128 caracteres."
  }
}

variable "auth_token_update_strategy" {
  type        = string
  description = "Estratégia ao trocar o auth_token: 'SET', 'ROTATE' ou 'DELETE'."
  default     = "ROTATE"

  validation {
    condition     = contains(["SET", "ROTATE", "DELETE"], var.auth_token_update_strategy)
    error_message = "auth_token_update_strategy deve ser SET, ROTATE ou DELETE."
  }
}

variable "num_cache_nodes" {
  type        = number
  description = "Quantidade de nós no replication group (1 primário + réplicas)."
  default     = 1

  validation {
    condition     = var.num_cache_nodes >= 1 && var.num_cache_nodes <= 6
    error_message = "num_cache_nodes deve estar entre 1 e 6."
  }
}

variable "valkey_parameter_group_name" {
  type        = string
  description = "Parameter group associado ao cluster."
  default     = "default.valkey8"
}

variable "valkey_engine_version" {
  type        = string
  description = "Versão do engine Valkey."
  default     = "8.2"
}

variable "snapshot_retention_limit" {
  type        = number
  description = "Dias de retenção dos snapshots automáticos. 0 desliga os snapshots."
  default     = 1

  validation {
    condition     = var.snapshot_retention_limit >= 0 && var.snapshot_retention_limit <= 35
    error_message = "snapshot_retention_limit deve estar entre 0 e 35."
  }
}

variable "snapshot_window" {
  type        = string
  description = "Janela diária do snapshot (UTC, hh24:mi-hh24:mi, mínimo 60 minutos). Não pode sobrepor a maintenance_window."
  default     = "03:00-04:00"
}

variable "maintenance_window" {
  type        = string
  description = "Janela semanal de manutenção (UTC, ddd:hh24:mi-ddd:hh24:mi)."
  default     = "sun:05:00-sun:06:00"
}

variable "valkey_port" {
  type        = number
  description = "Porta em que o cache aceita conexões."
  default     = 6379
}

variable "valkey_subnet_group" {
  type        = string
  description = "Nome do ElastiCache subnet group (subnets privadas)."
}

variable "vpc_id" {
  type        = string
  description = "ID da VPC onde o security group será criado."
}

variable "allowed_cidr_blocks" {
  type        = list(string)
  description = "CIDRs autorizados a acessar a porta do Valkey."
}

variable "additional_ingress_rules" {
  type = list(object({
    cidr_blocks = list(string)
    description = string
  }))
  description = "Regras de ingress extras na porta do Valkey, cada uma com sua própria descrição (ex.: separar o CIDR da VPN do restante)."
  default     = []
}

variable "environment" {
  type        = string
  description = "Ambiente (ex.: producao, homologacao). Em produção os alarmes são criados automaticamente."
}

# Tags padrão (repassadas ao módulo finops-tags)
variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner). Vazio usa platform-team."
  default     = ""
}

variable "finops_env" {
  type        = string
  description = "Ambiente já normalizado (tag Environment). Vazio deriva de environment."
  default     = ""
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). Vazio usa valkey_name."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Vazio usa valkey_name."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter). Vazio deriva de finops_owner."
  default     = ""
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais aplicadas a todos os recursos."
  default     = {}
}

# Alarmes do CloudWatch
variable "enable_cloudwatch_alarms" {
  type        = bool
  description = "Chave geral dos alarmes. false desliga os alarmes em qualquer ambiente."
  default     = true
}

variable "cloudwatch_alarm_enabled" {
  type        = bool
  description = "Força (true) ou desliga (false) os alarmes independentemente do ambiente. null segue a detecção de produção."
  default     = null
}

variable "sns_topic_arn" {
  type        = string
  description = "ARN do tópico SNS que recebe os alarmes. Sem ele, nenhum alarme é criado."
  default     = ""
}

variable "cpu_threshold" {
  type        = number
  description = "Limite de CPU (%) para o alarme."
  default     = 80
}

variable "engine_cpu_threshold" {
  type        = number
  description = "Limite de EngineCPUUtilization (%), a CPU da thread principal do Valkey."
  default     = 80
}

variable "evictions_threshold" {
  type        = number
  description = "Quantidade de evictions em 5 minutos que dispara o alarme."
  default     = 100
}

variable "replication_lag_threshold" {
  type        = number
  description = "Atraso de replicação (segundos) que dispara o alarme. Só usado com réplica (num_cache_nodes > 1)."
  default     = 30
}

variable "memory_usage_threshold" {
  type        = number
  description = "Limite de uso de memória (%) para o alarme."
  default     = 90
}

variable "current_connections_threshold" {
  type        = number
  description = "Limite de conexões simultâneas para o alarme (padrão pensado para cache.t4g.micro)."
  default     = 50
}
