locals {
  # Times donos de recursos aceitos na tag Owner.
  allowed_owners = [
    "platform-team",
    "payments-team",
    "data-team",
  ]

  allowed_cost_centers = ["platform", "engineering", "data"]
  allowed_envs         = ["producao", "homologacao", "shared"]

  # Normaliza os vários jeitos de escrever o ambiente para os valores aceitos.
  # A organização tem só duas contas de workload, então dev e sandbox caem em homologacao.
  env_synonyms = {
    prod   = "producao", producao = "producao", "produção" = "producao", production = "producao",
    hml    = "homologacao", homolog = "homologacao", homologacao = "homologacao", "homologação" = "homologacao", staging = "homologacao",
    dev    = "homologacao", develop = "homologacao", development = "homologacao", sandbox = "homologacao",
    shared = "shared", "shared-services" = "shared",
  }

  owner_resolved = var.finops_owner != "" ? lower(var.finops_owner) : "platform-team"

  env_input    = var.finops_env != "" ? var.finops_env : var.raw_environment
  env_resolved = local.env_input != "" ? lookup(local.env_synonyms, lower(local.env_input), "") : ""

  # Centro de custo: usa o valor informado; se vazio, deriva do time dono.
  cost_center_resolved = (
    var.finops_cost_center != "" ? lower(var.finops_cost_center) :
    local.owner_resolved == "platform-team" ? "platform" :
    local.owner_resolved == "data-team" ? "data" :
    "engineering"
  )

  service_resolved  = lower(var.finops_service != "" ? var.finops_service : var.identifier)
  workload_resolved = lower(var.finops_workload != "" ? var.finops_workload : var.identifier)

  # Tags padrão da organização. Tags com valor vazio são descartadas
  # (as preconditions em outputs.tf barram as obrigatórias vazias).
  standard_tags = { for k, v in {
    Environment = local.env_resolved
    Owner       = local.owner_resolved
    CostCenter  = local.cost_center_resolved
    ManagedBy   = "terraform"
    Repository  = var.repository
    Service     = local.service_resolved
    Workload    = local.workload_resolved
  } : k => v if v != "" }
}
