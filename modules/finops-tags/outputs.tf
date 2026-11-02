output "tags" {
  description = "Tags padrão resolvidas (Environment, Owner, CostCenter, ManagedBy, Repository, Service, Workload). Faça merge com Name e var.tags no módulo chamador."
  value       = local.standard_tags

  precondition {
    condition     = contains(local.allowed_owners, try(local.standard_tags["Owner"], ""))
    error_message = "Owner precisa ser um de: ${join(", ", local.allowed_owners)}. Valor atual: '${try(local.standard_tags["Owner"], "")}'."
  }

  precondition {
    condition     = contains(local.allowed_envs, try(local.standard_tags["Environment"], ""))
    error_message = "Environment é obrigatório e precisa ser um de: ${join(", ", local.allowed_envs)} (ou um sinônimo conhecido). Valor atual: '${try(local.standard_tags["Environment"], "")}'."
  }

  precondition {
    condition     = contains(local.allowed_cost_centers, try(local.standard_tags["CostCenter"], ""))
    error_message = "CostCenter precisa ser um de: ${join(", ", local.allowed_cost_centers)}. Valor atual: '${try(local.standard_tags["CostCenter"], "")}'."
  }

  precondition {
    condition     = can(regex("^[a-z0-9-]+$", try(local.standard_tags["Workload"], "")))
    error_message = "Workload é obrigatório (minúsculas, números e hífen). Valor atual: '${try(local.standard_tags["Workload"], "")}'."
  }

  precondition {
    condition     = can(regex("^[a-z0-9-]+$", try(local.standard_tags["Service"], "")))
    error_message = "Service é obrigatório (minúsculas, números e hífen). Valor atual: '${try(local.standard_tags["Service"], "")}'."
  }
}

output "environment" {
  description = "Ambiente normalizado (producao, homologacao ou shared)."
  value       = local.env_resolved
}

output "owner" {
  description = "Time dono resolvido."
  value       = local.owner_resolved
}

output "cost_center" {
  description = "Centro de custo resolvido."
  value       = local.cost_center_resolved
}
