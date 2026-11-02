variable "identifier" {
  type        = string
  description = "Identificador da instância RDS (ex.: acme-producao-orders-api-db)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,62}$", var.identifier))
    error_message = "identifier deve começar com letra e usar apenas minúsculas, números e hífen (até 63 caracteres)."
  }
}

variable "engine" {
  type        = string
  description = "Engine do banco: postgres ou mysql."
  default     = "postgres"

  validation {
    condition     = contains(["postgres", "mysql"], var.engine)
    error_message = "engine deve ser 'postgres' ou 'mysql'."
  }
}

variable "engine_version" {
  type        = string
  description = "Versão do engine (para mysql, use por exemplo 8.4.8)."
  default     = "18.3"
}

variable "instance_class" {
  type        = string
  description = "Classe da instância."
  default     = "db.t4g.micro"
}

variable "multi_az" {
  type        = bool
  description = "Cria a instância em Multi-AZ."
  default     = false
}

variable "allocated_storage" {
  type        = number
  description = "Armazenamento alocado em GB (também é a base de cálculo dos alarmes de espaço livre)."
  default     = 20
}

variable "max_allocated_storage" {
  type        = number
  description = "Limite do storage autoscaling em GB."
  default     = 25
}

variable "storage_type" {
  type        = string
  description = "Tipo de storage: gp3, gp2, io1, io2 ou standard."
  default     = "gp3"
}

variable "storage_encrypted" {
  type        = bool
  description = "Criptografa o storage da instância (e, por consequência, snapshots e réplicas)."
  default     = true
}

variable "db_name" {
  type        = string
  description = "Nome do banco criado junto com a instância."
}

variable "username" {
  type        = string
  description = "Usuário master."
  default     = "admin"
}

variable "password_length" {
  type        = number
  description = "Tamanho da senha master gerada."
  default     = 16

  validation {
    condition     = var.password_length >= 16
    error_message = "password_length deve ser pelo menos 16."
  }
}

variable "override_special" {
  type        = string
  description = "Caracteres especiais permitidos na senha gerada. Mudar este valor gera uma nova senha."
  default     = "_!#$%^&*()-=+?"
}

variable "port" {
  type        = number
  description = "Porta do banco (5432 para postgres, 3306 para mysql)."
  default     = 5432
}

variable "vpc_id" {
  type        = string
  description = "VPC onde o security group será criado."
}

variable "subnet_ids" {
  type        = list(string)
  description = "Subnets privadas do DB subnet group (pelo menos duas AZs)."

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Informe pelo menos duas subnets."
  }
}

variable "allowed_cidr_blocks" {
  type        = list(string)
  description = "CIDRs autorizados a acessar a porta do banco."

  validation {
    condition     = !contains(var.allowed_cidr_blocks, "0.0.0.0/0")
    error_message = "Não libere o banco para 0.0.0.0/0."
  }
}

variable "environment" {
  type        = string
  description = "Ambiente (ex.: producao, homologacao). Em produção os alarmes são criados automaticamente."
}

variable "parameters" {
  type = list(object({
    name         = string
    value        = string
    apply_method = optional(string)
  }))
  description = "Parâmetros do parameter group."
  default     = []
}

variable "parameter_group_family" {
  type        = string
  description = "Família do parameter group (ex.: postgres17). null usa postgres18 para postgres e mysql8.4 para mysql."
  default     = null
}

variable "parameter_group_name_override" {
  type        = string
  description = "Aponta a instância para um parameter group já existente (não gerenciado pelo módulo), em vez do criado por ele. Útil ao importar instâncias legadas."
  default     = null
}

variable "apply_immediately" {
  type        = bool
  description = "Aplica alterações imediatamente em vez de esperar a janela de manutenção."
  default     = true
}

variable "allow_major_version_upgrade" {
  type        = bool
  description = "Permite upgrade de versão major."
  default     = false
}

variable "auto_minor_version_upgrade" {
  type        = bool
  description = "Aplica upgrades de versão minor automaticamente na janela de manutenção."
  default     = false
}

variable "deletion_protection" {
  type        = bool
  description = "Habilita proteção contra exclusão."
  default     = false
}

variable "backup_retention_period" {
  type        = number
  description = "Dias de retenção dos backups automáticos."
  default     = 1
}

variable "maintenance_window" {
  type        = string
  description = "Janela de manutenção (UTC)."
  default     = "Mon:00:00-Mon:03:00"
}

variable "backup_window" {
  type        = string
  description = "Janela diária de backup (UTC)."
  default     = "03:00-04:00"
}

variable "skip_final_snapshot" {
  type        = bool
  description = "Não cria snapshot final ao excluir a instância. Use false em produção."
  default     = true
}

variable "publicly_accessible" {
  type        = bool
  description = "Expõe a instância com IP público. Mantenha false."
  default     = false
}

variable "copy_tags_to_snapshot" {
  type        = bool
  description = "Copia as tags da instância para os snapshots."
  default     = false
}

variable "performance_insights_enabled" {
  type        = bool
  description = "Habilita o Performance Insights (necessário para os alarmes de DBLoad)."
  default     = false
}

variable "performance_insights_retention_period" {
  type        = number
  description = "Retenção do Performance Insights em dias (7 é a faixa gratuita)."
  default     = 7
}

variable "monitoring_interval" {
  type        = number
  description = "Intervalo em segundos do Enhanced Monitoring. 0 desabilita."
  default     = 0

  validation {
    condition     = contains([0, 1, 5, 10, 15, 30, 60], var.monitoring_interval)
    error_message = "monitoring_interval deve ser 0, 1, 5, 10, 15, 30 ou 60."
  }
}

variable "monitoring_role_arn" {
  type        = string
  description = "ARN da role do Enhanced Monitoring (obrigatório quando monitoring_interval > 0)."
  default     = null
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais."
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
  description = "Limite de CPU (%)."
  default     = 90
}

variable "storage_critical_percentage" {
  type        = number
  description = "Percentual de espaço livre que dispara o alarme crítico."
  default     = 10
}

variable "storage_warning_percentage" {
  type        = number
  description = "Percentual de espaço livre que dispara o alarme de aviso."
  default     = 15
}

variable "disk_queue_depth_threshold" {
  type        = number
  description = "Limite de operações de I/O pendentes (DiskQueueDepth)."
  default     = 8
}

variable "freeable_memory_threshold" {
  type        = number
  description = "Memória livre mínima em bytes."
  default     = 150000000 # 150 MB
}

variable "swap_threshold" {
  type        = number
  description = "Uso máximo de swap em bytes."
  default     = 200000000 # 200 MB
}

variable "dbload_cpu_threshold" {
  type        = number
  description = "Limite de DBLoadCPU (sessões ativas em CPU). Padrão pensado para t4g.micro."
  default     = 1.5
}

variable "dbload_threshold" {
  type        = number
  description = "Limite de DBLoad (sessões ativas). Padrão pensado para t4g.micro."
  default     = 2.0
}

variable "database_connections_threshold" {
  type        = number
  description = "Limite de conexões. Padrão pensado para t4g.micro."
  default     = 20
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
  description = "Serviço (tag Service). Vazio usa identifier."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Vazio usa identifier."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter). Vazio deriva de finops_owner."
  default     = ""
}
