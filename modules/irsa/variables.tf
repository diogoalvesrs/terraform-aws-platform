variable "name" {
  type        = string
  description = "Nome base da role e da policy (recebe o ambiente como sufixo, ex.: orders-api-role-producao)."
}

variable "environment" {
  type        = string
  description = "Ambiente (ex.: producao, homologacao)."
}

variable "aws_account_id" {
  type        = string
  description = "ID da conta AWS do OIDC provider. Opcional: se omitido, é detectado pela identidade do provider."
  default     = null

  validation {
    condition     = var.aws_account_id == null || can(regex("^[0-9]{12}$", coalesce(var.aws_account_id, "x")))
    error_message = "aws_account_id deve ter 12 dígitos."
  }
}

variable "aws_region" {
  type        = string
  description = "Região AWS (informativo; a região efetiva vem do provider)."
  default     = "sa-east-1"
}

variable "eks_cluster_name" {
  type        = string
  description = "Nome do cluster EKS cujo OIDC provider será confiado."
}

variable "namespace" {
  type        = string
  description = "Namespace Kubernetes da ServiceAccount."
}

variable "service_account_name" {
  type        = string
  description = "Nome de uma única ServiceAccount (correspondência exata). Ignorado quando service_account_names é informado."
  default     = null
}

variable "service_account_names" {
  type        = list(string)
  description = "Lista de ServiceAccounts do namespace (comparadas com StringLike, aceita curinga \"*\"). Tem precedência sobre service_account_name."
  default     = null
}

variable "policy_json" {
  type        = string
  description = "Documento JSON da policy IAM customizada (use este OU aws_managed_policy_arns, ou ambos)."
  default     = null
}

variable "aws_managed_policy_arns" {
  type        = list(string)
  description = "ARNs de policies gerenciadas a anexar à role."
  default     = []
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais."
  default     = {}
}

# Nomes customizados (compatibilidade com recursos já existentes)
variable "custom_policy_name" {
  type        = string
  description = "Nome customizado da policy (substitui o padrão <name>-policy-<environment>)."
  default     = null
}

variable "custom_role_name" {
  type        = string
  description = "Nome customizado da role (substitui o padrão <name>-role-<environment>)."
  default     = null
}

variable "policy_description" {
  type        = string
  description = "Descrição customizada da policy."
  default     = null
}

variable "policy_name_tag" {
  type        = string
  description = "Valor customizado da tag Name da policy."
  default     = null
}

variable "role_name_tag" {
  type        = string
  description = "Valor customizado da tag Name da role."
  default     = null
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
  description = "Serviço (tag Service). Vazio usa name."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Vazio usa name."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter). Vazio deriva de finops_owner."
  default     = ""
}
