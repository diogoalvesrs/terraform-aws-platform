variable "app_name" {
  type        = string
  description = "Nome da aplicação. Compõe o nome da fila (<app_name>-<app_local>) e é fallback das tags Service e Workload."
}

variable "app_local" {
  type        = string
  description = "Ambiente da aplicação (ex.: producao, homologacao)."
}

variable "fifo" {
  type        = bool
  description = "Cria filas FIFO (fila e DLQ)."
}

variable "visibility_timeout_seconds" {
  type        = number
  description = "Visibility timeout em segundos. Com Lambda, deve ser maior ou igual ao timeout da função."

  validation {
    condition     = var.visibility_timeout_seconds >= 0 && var.visibility_timeout_seconds <= 43200
    error_message = "visibility_timeout_seconds deve estar entre 0 e 43200."
  }
}

variable "trigger_lambda" {
  type        = string
  description = "Nome da função Lambda acionada pela fila (opcional)."
  default     = null
}

variable "max_message_size" {
  type        = number
  description = "Tamanho máximo da mensagem em bytes, aplicado à fila e à DLQ (a DLQ precisa aceitar o que a fila redireciona)."
  default     = 262144

  validation {
    condition     = var.max_message_size >= 1024 && var.max_message_size <= 262144
    error_message = "max_message_size deve estar entre 1024 e 262144 bytes (limite do provider aws 5.x)."
  }
}

variable "high_throughput" {
  type        = bool
  description = "Habilita o modo de alta vazão das filas FIFO (deduplicação e limite por message group)."
  default     = false
}

variable "content_based_deduplication" {
  type        = bool
  description = "Deduplicação por hash SHA-256 do conteúdo. Sem ela, o produtor precisa enviar MessageDeduplicationId. Só vale para FIFO."
  default     = false

  validation {
    condition     = !(var.content_based_deduplication && !var.fifo)
    error_message = "content_based_deduplication só pode ser true se fifo for true."
  }
}

variable "message_retention_seconds" {
  type        = number
  description = "Retenção das mensagens da fila principal em segundos (padrão 4 dias). A DLQ guarda por mais tempo (dlq_message_retention_seconds)."
  default     = 345600

  validation {
    condition     = var.message_retention_seconds >= 60 && var.message_retention_seconds <= 1209600
    error_message = "message_retention_seconds deve estar entre 60 e 1209600 (14 dias)."
  }
}

variable "dlq_message_retention_seconds" {
  type        = number
  description = "Retenção das mensagens da DLQ em segundos (padrão 14 dias, o máximo). Deve ser maior que a da fila principal: a idade da mensagem conta desde o envio original."
  default     = 1209600

  validation {
    condition     = var.dlq_message_retention_seconds >= 60 && var.dlq_message_retention_seconds <= 1209600
    error_message = "dlq_message_retention_seconds deve estar entre 60 e 1209600 (14 dias)."
  }
}

variable "enable_dlq" {
  type        = bool
  description = "Liga a redrive policy para a DLQ (mensagens que falham repetidamente vão para a DLQ)."
  default     = true
}

variable "max_receive_count" {
  type        = number
  description = "Quantas vezes uma mensagem pode ser recebida antes de ir para a DLQ."
  default     = 5
}

variable "additional_aws_accounts" {
  type        = list(string)
  description = "IDs de contas AWS adicionais com acesso à fila. A conta atual é sempre incluída."
  default     = []

  validation {
    condition     = alltrue([for a in var.additional_aws_accounts : can(regex("^[0-9]{12}$", a))])
    error_message = "Cada item de additional_aws_accounts deve ter 12 dígitos."
  }
}

variable "additional_principal_arns" {
  type        = list(string)
  description = "ARNs de principals IAM (roles ou usuários) autorizados na policy da fila e da DLQ. Prefira isto a liberar contas inteiras."
  default     = []
}

variable "additional_principal_actions" {
  type        = list(string)
  description = "Ações SQS concedidas a additional_principal_arns."
  default     = ["SQS:*"]
}

variable "queue_name_override" {
  type        = string
  description = "Nome exato da fila (substitui <app_name>-<app_local>). Para FIFO, deve terminar com .fifo. A DLQ recebe o sufixo _dlq."
  default     = null
}

variable "sns_subscription_topic_arns" {
  type        = list(string)
  description = "ARNs de tópicos SNS em que a fila será assinada. Também adiciona à policy da fila a permissão SQS:SendMessage para esses tópicos."
  default     = []
}

variable "sns_raw_message_delivery" {
  type        = bool
  description = "Entrega o payload publicado sem o envelope do SNS."
  default     = false
}

# Tags padrão (repassadas ao módulo finops-tags)
variable "finops_env" {
  type        = string
  description = "Ambiente já normalizado (tag Environment). null deriva de app_local."
  default     = null
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). null usa app_name."
  default     = null
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). null usa app_name."
  default     = null
}

variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner). null usa platform-team."
  default     = null
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter). null deriva de finops_owner."
  default     = null
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais aplicadas à fila e à DLQ."
  default     = {}
}

variable "additional_policy_statements" {
  type        = any
  description = "(Opcional) Statements extras (ex.: Deny de perímetro de rede) somados à policy da fila e da DLQ. Informe sem Resource: o módulo preenche com o ARN de cada fila."
  default     = []
}

# Alarmes do CloudWatch
variable "alarm_sns_topic_arn" {
  type        = string
  description = "ARN do tópico SNS que recebe os alarmes (DLQ com mensagens e idade da mensagem mais antiga). Vazio não cria alarmes."
  default     = ""
}

variable "oldest_message_age_threshold_seconds" {
  type        = number
  description = "Idade (segundos) da mensagem mais antiga da fila principal que dispara o alarme, por 15 minutos seguidos."
  default     = 3600
}
