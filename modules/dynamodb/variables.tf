variable "table_name" {
  type        = string
  description = "Nome exato da tabela DynamoDB. Não há sufixo automático de ambiente: a aplicação costuma referenciar a tabela pelo nome literal."
}

variable "app_local" {
  type        = string
  description = "Ambiente da tabela (producao, homologacao). Usado apenas nas tags."
}

variable "billing_mode" {
  type        = string
  description = "PAY_PER_REQUEST (on-demand) ou PROVISIONED."
  default     = "PAY_PER_REQUEST"

  validation {
    condition     = contains(["PAY_PER_REQUEST", "PROVISIONED"], var.billing_mode)
    error_message = "billing_mode deve ser PAY_PER_REQUEST ou PROVISIONED."
  }
}

variable "hash_key" {
  type        = string
  description = "Atributo usado como partition key (KeyType=HASH no aws-cli)."
}

variable "range_key" {
  type        = string
  description = "Atributo usado como sort key (KeyType=RANGE no aws-cli). Null para tabela só com partition key."
  default     = null
}

variable "attributes" {
  type = list(object({
    name = string
    type = string
  }))
  description = "Atributos que participam de alguma chave (tabela, GSI ou LSI). Tipos: S (string), N (number), B (binary). Atributos que não são chave NÃO devem ser declarados aqui."

  validation {
    condition     = alltrue([for a in var.attributes : contains(["S", "N", "B"], a.type)])
    error_message = "type de cada atributo deve ser S, N ou B."
  }

  validation {
    condition     = length(var.attributes) == length(distinct([for a in var.attributes : a.name]))
    error_message = "Há atributos duplicados na lista attributes."
  }
}

variable "read_capacity" {
  type        = number
  description = "RCU. Obrigatório e usado somente quando billing_mode = PROVISIONED."
  default     = null
}

variable "write_capacity" {
  type        = number
  description = "WCU. Obrigatório e usado somente quando billing_mode = PROVISIONED."
  default     = null
}

variable "ttl_attribute_name" {
  type        = string
  description = "Atributo com o epoch (segundos) de expiração do item. Quando definido, habilita TTL. Null desabilita."
  default     = null
}

variable "point_in_time_recovery_enabled" {
  type        = bool
  description = "PITR: permite restore para qualquer segundo dos últimos 35 dias. Cobrado por GB armazenado."
  default     = true
}

variable "deletion_protection_enabled" {
  type        = bool
  description = "Impede o delete da tabela, inclusive via terraform destroy. Precisa ser desligado num apply antes de destruir."
  default     = true
}

variable "server_side_encryption_kms_key_arn" {
  type        = string
  description = "ARN de CMK do KMS para criptografia em repouso. Null usa a chave gerenciada pela AWS (sem custo adicional de KMS)."
  default     = null
}

variable "stream_enabled" {
  type        = bool
  description = "Habilita DynamoDB Streams (para acionar Lambda em mudanças, CDC etc.)."
  default     = false
}

variable "stream_view_type" {
  type        = string
  description = "Conteúdo do stream: KEYS_ONLY, NEW_IMAGE, OLD_IMAGE ou NEW_AND_OLD_IMAGES. Usado somente com stream_enabled = true."
  default     = "NEW_AND_OLD_IMAGES"

  validation {
    condition     = contains(["KEYS_ONLY", "NEW_IMAGE", "OLD_IMAGE", "NEW_AND_OLD_IMAGES"], var.stream_view_type)
    error_message = "stream_view_type inválido."
  }
}

variable "table_class" {
  type        = string
  description = "STANDARD ou STANDARD_INFREQUENT_ACCESS. A segunda é mais barata em armazenamento e mais cara por request: vale para tabelas grandes e pouco lidas."
  default     = "STANDARD"

  validation {
    condition     = contains(["STANDARD", "STANDARD_INFREQUENT_ACCESS"], var.table_class)
    error_message = "table_class deve ser STANDARD ou STANDARD_INFREQUENT_ACCESS."
  }
}

variable "global_secondary_indexes" {
  type = list(object({
    name               = string
    hash_key           = string
    range_key          = optional(string)
    projection_type    = optional(string, "ALL")
    non_key_attributes = optional(list(string))
    read_capacity      = optional(number)
    write_capacity     = optional(number)
  }))
  description = "GSIs da tabela. As chaves usadas aqui também precisam estar em var.attributes. read/write_capacity somente com billing_mode = PROVISIONED."
  default     = []

  validation {
    condition     = alltrue([for gsi in var.global_secondary_indexes : contains(["ALL", "KEYS_ONLY", "INCLUDE"], gsi.projection_type)])
    error_message = "projection_type de GSI deve ser ALL, KEYS_ONLY ou INCLUDE."
  }

  validation {
    condition     = alltrue([for gsi in var.global_secondary_indexes : gsi.projection_type == "INCLUDE" ? gsi.non_key_attributes != null : gsi.non_key_attributes == null])
    error_message = "non_key_attributes é obrigatório quando projection_type = INCLUDE e proibido nos outros casos."
  }
}

variable "local_secondary_indexes" {
  type = list(object({
    name               = string
    range_key          = string
    projection_type    = optional(string, "ALL")
    non_key_attributes = optional(list(string))
  }))
  description = "LSIs da tabela. ATENÇÃO: LSI só pode ser criada junto com a tabela (adicionar depois força replace). Exige range_key na tabela."
  default     = []

  validation {
    condition     = alltrue([for lsi in var.local_secondary_indexes : contains(["ALL", "KEYS_ONLY", "INCLUDE"], lsi.projection_type)])
    error_message = "projection_type de LSI deve ser ALL, KEYS_ONLY ou INCLUDE."
  }
}

variable "finops_env" {
  type        = string
  description = "Ambiente normalizado (tag Environment). Se null, deriva de app_local."
  default     = null
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). Se null, usa table_name."
  default     = null
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Se null, usa table_name."
  default     = null
}

variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner)."
  default     = null
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter)."
  default     = null
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais, mescladas por cima das tags padrão do módulo."
  default     = {}
}

variable "resource_policy" {
  type        = string
  description = "(Opcional) Policy de recurso da tabela em JSON (ex.: negar acesso fora do VPC endpoint de gateway). Null não cria policy."
  default     = null
}
