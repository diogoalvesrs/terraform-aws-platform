# ---------------------------------------------------------------------------
# Geral
# ---------------------------------------------------------------------------
variable "description" {
  description = "Descrição da política DLM. Aceita apenas letras, números, espaços e os caracteres - _ . / : @"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9 \\-_\\./:@]+$", var.description))
    error_message = "description só aceita letras, números, espaços e os caracteres - _ . / : @"
  }
}

variable "state" {
  description = "Estado da política: ENABLED ou DISABLED."
  type        = string
  default     = "ENABLED"

  validation {
    condition     = contains(["ENABLED", "DISABLED"], var.state)
    error_message = "state deve ser ENABLED ou DISABLED."
  }
}

variable "tags" {
  description = "Tags adicionais aplicadas a todos os recursos do módulo."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# IAM
# ---------------------------------------------------------------------------
variable "iam_role_name" {
  description = "Nome da role IAM criada para o DLM."
  type        = string
  default     = "DLM-Lifecycle-Role"
}

variable "execution_role_arn" {
  description = "ARN de uma role existente para o DLM. Quando informado, o módulo não cria recursos de IAM."
  type        = string
  default     = null
}

# ---------------------------------------------------------------------------
# Detalhes da política
# ---------------------------------------------------------------------------
variable "resource_locations" {
  description = "Onde ficam os recursos protegidos: CLOUD, LOCAL_ZONE ou OUTPOST."
  type        = list(string)
  default     = ["CLOUD"]

  validation {
    condition     = alltrue([for l in var.resource_locations : contains(["CLOUD", "LOCAL_ZONE", "OUTPOST"], l)])
    error_message = "Valores válidos: CLOUD, LOCAL_ZONE e OUTPOST."
  }
}

variable "target_tags" {
  description = "Tags que selecionam as instâncias alvo da política (qualquer uma delas)."
  type        = map(string)
}

variable "exclude_boot_volume" {
  description = "Exclui o volume raiz dos snapshots. Null omite o bloco parameters."
  type        = bool
  default     = null
}

# ---------------------------------------------------------------------------
# Schedules
# ---------------------------------------------------------------------------
variable "schedules" {
  description = "Lista de schedules do DLM. Ver README.md para exemplos."
  type = list(object({
    name        = string
    copy_tags   = optional(bool, false)
    tags_to_add = optional(map(string), {})
    create_rule = object({
      interval        = optional(number)
      interval_unit   = optional(string, "HOURS")
      times           = optional(list(string))
      cron_expression = optional(string)
      location        = optional(string, "CLOUD")
      scripts = optional(list(object({
        execution_handler                   = string
        execute_operation_on_script_failure = optional(bool, true)
        execution_handler_service           = optional(string, "AWS_SYSTEMS_MANAGER")
        execution_timeout                   = optional(number, 10)
        maximum_retry_count                 = optional(number, 0)
        stages                              = optional(list(string), ["PRE", "POST"])
      })), [])
    })
    retain_rule = object({
      count         = optional(number)
      interval      = optional(number)
      interval_unit = optional(string)
    })
    cross_region_copy_rules = optional(list(object({
      target    = string
      encrypted = optional(bool, false)
      cmk_arn   = optional(string)
      copy_tags = optional(bool, false)
      retain_rule = object({
        interval      = number
        interval_unit = string
      })
      deprecate_rule = optional(object({
        interval      = number
        interval_unit = string
      }))
    })), [])
    fast_restore_rule = optional(object({
      availability_zones = list(string)
      count              = optional(number)
      interval           = optional(number)
      interval_unit      = optional(string)
    }))
    share_rule = optional(object({
      target_accounts       = list(string)
      unshare_interval      = optional(number)
      unshare_interval_unit = optional(string)
    }))
    archive_rule = optional(object({
      retention_archive_tier = object({
        count         = optional(number)
        interval      = optional(number)
        interval_unit = optional(string)
      })
    }))
    deprecate_rule = optional(object({
      count         = optional(number)
      interval      = optional(number)
      interval_unit = optional(string)
    }))
  }))

  validation {
    condition     = length(var.schedules) > 0
    error_message = "Defina ao menos uma schedule."
  }

  validation {
    condition = alltrue([
      for s in var.schedules : (s.create_rule.interval != null) != (s.create_rule.cron_expression != null)
    ])
    error_message = "Cada create_rule precisa de 'interval' ou 'cron_expression', nunca os dois."
  }

  validation {
    condition = alltrue([
      for s in var.schedules : (s.retain_rule.count != null) != (s.retain_rule.interval != null && s.retain_rule.interval_unit != null)
    ])
    error_message = "Cada retain_rule precisa de 'count' ou do par 'interval' + 'interval_unit', nunca os dois."
  }

  validation {
    condition = alltrue([
      for s in var.schedules : s.fast_restore_rule == null ? true : (
        (s.fast_restore_rule.count != null) != (s.fast_restore_rule.interval != null && s.fast_restore_rule.interval_unit != null)
      )
    ])
    error_message = "Cada fast_restore_rule precisa de 'count' ou do par 'interval' + 'interval_unit', nunca os dois."
  }

  validation {
    condition = alltrue([
      for s in var.schedules : s.deprecate_rule == null ? true : (
        (s.deprecate_rule.count != null) != (s.deprecate_rule.interval != null && s.deprecate_rule.interval_unit != null)
      )
    ])
    error_message = "Cada deprecate_rule precisa de 'count' ou do par 'interval' + 'interval_unit', nunca os dois."
  }
}

# ---------------------------------------------------------------------------
# Nomes e tags
# ---------------------------------------------------------------------------
variable "account_name" {
  description = "Nome da conta AWS, usado no nome e nas tags. Ex.: acme-producao, acme-homologacao."
  type        = string
}

variable "finops_env" {
  description = "Ambiente (tag Environment). Ex.: producao, homologacao."
  type        = string
}

variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner)."
  default     = ""
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). Se vazio, usa account_name."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Se vazio, usa account_name."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter)."
  default     = ""
}
