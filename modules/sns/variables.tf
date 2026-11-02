variable "topic_name" {
  type        = string
  description = "Nome do tópico SNS. Para FIFO, o sufixo .fifo é adicionado automaticamente."

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,251}$", var.topic_name))
    error_message = "topic_name deve usar letras, números, hífen ou sublinhado (sem o sufixo .fifo)."
  }
}

variable "app_name" {
  type        = string
  description = "Nome da aplicação dona do tópico (fallback das tags Service e Workload)."
}

variable "app_local" {
  type        = string
  description = "Ambiente da aplicação (ex.: producao, homologacao)."
}

variable "fifo" {
  type        = bool
  description = "Cria um tópico FIFO. Padrão false (Standard: entrega ao menos uma vez, sem ordem garantida)."
  default     = false
}

variable "content_based_deduplication" {
  type        = bool
  description = "Deduplicação por hash SHA-256 do conteúdo. Sem ela, o publisher precisa enviar MessageDeduplicationId. Só vale para FIFO."
  default     = false

  validation {
    condition     = !(var.content_based_deduplication && !var.fifo)
    error_message = "content_based_deduplication só pode ser true se fifo for true."
  }
}

variable "kms_master_key_id" {
  type        = string
  description = "ID ou alias da chave KMS para criptografia em repouso. Padrão: chave gerenciada alias/aws/sns, que só serve para publicadores IAM da conta: serviços como EventBridge e CloudWatch não conseguem usar a chave gerenciada e precisam de CMK com key policy própria. Com CMK, assinantes de outros serviços precisam de kms:Decrypt na chave. null desliga a criptografia (não recomendado)."
  default     = "alias/aws/sns"
}

variable "publisher_role_arns" {
  type        = list(string)
  description = "ARNs de roles IAM autorizadas a publicar (sns:Publish) via topic policy. A policy padrão já libera principals da própria conta."
  default     = []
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
  description = "Tags adicionais aplicadas ao tópico."
  default     = {}
}

variable "additional_policy_statements" {
  type        = any
  description = "(Opcional) Statements extras (ex.: Deny de perímetro de rede) somados à topic policy. Informe sem Resource: o módulo preenche com o ARN do tópico."
  default     = []
}
