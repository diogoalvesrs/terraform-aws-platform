variable "secret_name" {
  type        = string
  description = "Nome do secret (ex.: acme/producao/orders-api)."
}

variable "description" {
  type        = string
  description = "Descrição do secret."
  default     = "Secret managed by Terraform"
}

variable "environment" {
  type        = string
  description = "Ambiente (ex.: producao, homologacao). Usado na tag Environment quando finops_env não é informado."
  default     = ""
}

variable "recovery_window_in_days" {
  type        = number
  description = "Dias que o Secrets Manager aguarda antes de excluir o secret de vez (0 exclui na hora)."
  default     = 7

  validation {
    condition     = var.recovery_window_in_days == 0 || (var.recovery_window_in_days >= 7 && var.recovery_window_in_days <= 30)
    error_message = "recovery_window_in_days deve ser 0 ou estar entre 7 e 30."
  }
}

variable "kms_key_id" {
  type        = string
  description = "ARN ou alias da chave KMS do secret. null usa a chave gerenciada aws/secretsmanager."
  default     = null
}

variable "create_initial_version" {
  type        = bool
  description = "Cria uma versão inicial com placeholders e/ou valores aleatórios. Depois disso, o Terraform ignora mudanças no conteúdo."
  default     = true
}

variable "initial_secret_value" {
  type        = map(string)
  description = "Chaves do JSON inicial com valores PLACEHOLDER (ex.: CHANGE_ME). Nunca coloque valores reais aqui: eles iriam para o código e para o state."
  default     = {}
  sensitive   = true
}

variable "random_password_keys" {
  type        = list(string)
  description = "Chaves do JSON inicial cujo valor é gerado com random_password (ex.: segredos internos que a própria plataforma pode inventar)."
  default     = []
}

variable "random_password_length" {
  type        = number
  description = "Tamanho dos valores gerados para random_password_keys."
  default     = 32

  validation {
    condition     = var.random_password_length >= 16
    error_message = "random_password_length deve ser pelo menos 16."
  }
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais."
  default     = {}
}

variable "management_policy" {
  type        = bool
  description = "Anexa uma resource policy que libera o administrador SSO (AWSReservedSSO_AdministratorAccess_*), as ações de gestão para a role do Terraform (sem GetSecretValue) e os principals configurados, negando explicitamente todos os outros."
  default     = true
}

variable "secrets_eks" {
  type        = bool
  description = "Concede leitura à role do External Secrets Operator (qualquer role cujo nome contenha external-secrets-secrets-manager)."
  default     = false
}

variable "readonly_principal_patterns" {
  type        = list(string)
  description = "Padrões ou ARNs exatos (StringLike em aws:PrincipalArn) com acesso somente leitura (inclui GetSecretValue), excluídos do DenyOtherPrincipals. Por ser condição e não principal, aceita roles que ainda não existem. Útil para roles SSO com sufixo aleatório, ex.: arn:aws:iam::<conta>:role/*AWSReservedSSO_<permission-set>_*."
  default     = []
}

variable "additional_principals" {
  type = list(object({
    sid       = string
    actions   = list(string)
    role_arns = list(string)
  }))
  description = "Statements Allow extras na resource policy (SID, ações e ARNs de roles). Esses principals também ficam fora do DenyOtherPrincipals."
  default     = []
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
  description = "Serviço (tag Service). Vazio usa o nome do secret normalizado."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Vazio usa o nome do secret normalizado."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter). Vazio deriva de finops_owner."
  default     = ""
}

variable "additional_policy_json" {
  type        = string
  description = "(Opcional) Policy JSON com statements extras somados à resource policy (ex.: negar leitura que não venha do IP do NAT, com aws:SourceIp). Só vale com management_policy = true. Use SIDs únicos."
  default     = null
}
