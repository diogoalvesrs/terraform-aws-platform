variable "cluster_name" {
  type        = string
  description = "Nome do cluster EKS onde o Crossplane roda."
}

variable "region" {
  type        = string
  description = "Região AWS onde o Crossplane pode criar recursos (aplicada como condição nas policies)."
  default     = "sa-east-1"
}

variable "namespace" {
  type        = string
  description = "Namespace do provider AWS do Crossplane (Pod Identity)."
  default     = "crossplane-system"
}

variable "service_account" {
  type        = string
  description = "Service account do provider AWS do Crossplane (Pod Identity)."
  default     = "provider-aws"
}

variable "tags" {
  type        = map(string)
  description = "Tags aplicadas a todos os recursos (ex.: saída do módulo finops-tags)."
  default     = {}
}

variable "datalake_read_buckets" {
  type        = list(string)
  description = "Buckets S3 (inclusive de outras contas) que as roles filhas do Crossplane podem ler."
  default     = []
}

variable "datalake_write_buckets" {
  type        = list(string)
  description = "Buckets S3 (inclusive de outras contas) em que as roles filhas do Crossplane podem gravar."
  default     = []
}

variable "assume_role_targets" {
  type        = list(string)
  description = "ARNs exatos de roles IAM que as roles filhas do Crossplane podem assumir."
  default     = []

  validation {
    condition     = alltrue([for arn in var.assume_role_targets : can(regex("^arn:aws:iam::[0-9]{12}:role/", arn))])
    error_message = "assume_role_targets aceita apenas ARNs de role IAM."
  }
}

variable "passable_role_prefixes" {
  type        = list(string)
  description = "Prefixos de roles que o Crossplane pode passar (iam:PassRole) para o EKS Pod Identity."
  default     = ["crossplane-", "ExternalDNSRole-", "CNPGBackupRole-"]
}

variable "enable_ecr" {
  type        = bool
  description = "Permite ao Crossplane gerenciar repositórios ECR com tag ManagedBy=crossplane nesta conta."
  default     = false
}

variable "route53_zone_ids" {
  type        = list(string)
  description = "IDs das hosted zones (ex.: Z0123456789ABCDEFGHIJ) em que o Crossplane e as roles filhas podem alterar registros (route53:ChangeResourceRecordSets). Lista vazia não libera nenhuma alteração."
  default     = []

  validation {
    condition     = alltrue([for id in var.route53_zone_ids : can(regex("^Z[A-Z0-9]+$", id))])
    error_message = "route53_zone_ids aceita apenas IDs de hosted zone (sem o prefixo /hostedzone/)."
  }
}
