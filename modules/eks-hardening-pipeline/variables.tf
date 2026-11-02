variable "region" {
  type        = string
  description = "Região AWS onde a esteira e o cluster EKS alvo ficam."
}

variable "name_prefix" {
  type        = string
  default     = "eks-hardening-pipeline"
  description = "Prefixo dos nomes dos recursos e valor da tag pipeline (base da condição de IAM que restringe deregister/delete de AMIs)."
}

variable "eks_cluster_name" {
  type        = string
  description = "Nome do cluster EKS cuja versão orienta quais AMIs gerar (atual + versions_ahead)."
}

variable "versions_ahead" {
  type        = number
  default     = 2
  description = "Quantas versões minor à frente da versão atual do cluster também ganham AMI."

  validation {
    condition     = var.versions_ahead >= 0 && var.versions_ahead <= 3
    error_message = "versions_ahead deve estar entre 0 e 3."
  }
}

variable "ami_architecture" {
  type        = string
  default     = "x86_64"
  description = "Arquitetura da AMI base otimizada do EKS (x86_64 ou arm64)."

  validation {
    condition     = contains(["x86_64", "arm64"], var.ami_architecture)
    error_message = "ami_architecture precisa ser 'x86_64' ou 'arm64'."
  }
}

variable "keep_last_per_version" {
  type        = number
  default     = 1
  description = "Quantas AMIs manter por versão do EKS na retenção (as mais recentes); as demais são removidas com seus snapshots."

  validation {
    condition     = var.keep_last_per_version >= 1
    error_message = "keep_last_per_version deve ser pelo menos 1."
  }
}

variable "schedule_expression" {
  type        = string
  default     = "cron(0 12 * * ? *)"
  description = "Expressão do EventBridge que dispara a orquestração (descoberta de AMI base nova ou drift). Padrão: todo dia às 12h UTC (9h em Brasília)."
}

variable "component_version" {
  type        = string
  default     = "1.0.0"
  description = "Versão semântica do component de hardening. Só precisa de bump quando components/pci-hardening.yaml.tftpl mudar; mudanças em scripts/hardening.sh já disparam rebuild pela tag script-md5."

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.component_version))
    error_message = "component_version precisa estar no formato X.Y.Z."
  }
}

variable "trusted_cidrs" {
  type        = list(string)
  default     = ["10.10.0.0/16"]
  description = "CIDRs liberados no firewall do node (nftables/iptables) pelo hardening.sh. Normalmente o CIDR da VPC do ambiente. Errar o valor deixa o node inacessível para kubelet, webhooks e CoreDNS."

  validation {
    condition     = alltrue([for c in var.trusted_cidrs : can(cidrhost(c, 0))])
    error_message = "trusted_cidrs precisa conter apenas CIDRs válidos."
  }
}

variable "cloudwatch_log_group_prefix" {
  type        = string
  default     = "acme-eks-nodes"
  description = "Prefixo dos log groups do CloudWatch Agent configurados pelo hardening.sh (ex.: <prefixo>-CLAMAV, <prefixo>-secure-log)."
}

# ---------------------------------------------------------------------------
# Rede da instância de build do Image Builder
# ---------------------------------------------------------------------------
variable "build_subnet_id" {
  type        = string
  description = "Subnet privada onde a instância temporária de build do Image Builder sobe."
}

variable "build_security_group_ids" {
  type        = list(string)
  description = "Security groups da instância de build (tipicamente o node security group do cluster, para reproduzir as regras de rede dos nodes reais)."
}

variable "terminate_instance_on_failure" {
  type        = bool
  default     = true
  description = "Se true, o Image Builder termina a instância de build quando a build falha. false preserva a instância para investigação (útil em homologação)."
}

variable "build_instance_types" {
  type        = list(string)
  default     = ["t3.medium"]
  description = "Tipos de instância candidatos para a instância temporária de build."
}

# ---------------------------------------------------------------------------
# Artefatos
# ---------------------------------------------------------------------------
variable "create_bucket" {
  type        = bool
  default     = true
  description = "Se true, cria um bucket S3 novo (via módulo s3) para os artefatos. Se false, usa artifacts_bucket_name como bucket existente."
}

variable "artifacts_bucket_name" {
  type        = string
  description = "Nome do bucket S3 de artefatos (criado se create_bucket = true, ou existente)."
}

variable "kms_key_arn" {
  type        = string
  default     = null
  description = "Chave KMS opcional para criptografar a AMI de saída e o volume raiz da recipe. Null usa a chave gerenciada aws/ebs. A chave precisa liberar a AWSServiceRoleForAutoScaling para os nodes subirem a partir da AMI."
}

# ---------------------------------------------------------------------------
# Disco raiz da AMI
# Se o launch template do node group não define block device mappings, o volume
# do node vem inteiro da AMI. Sem declarar aqui, a recipe herda o padrão da AMI
# base (disco pequeno e sem criptografia).
# ---------------------------------------------------------------------------
variable "root_volume_size_gib" {
  type        = number
  default     = 80
  description = "Tamanho do volume raiz (/dev/xvda) da AMI gerada, em GiB."
}

variable "root_volume_type" {
  type        = string
  default     = "gp3"
  description = "Tipo do volume raiz da AMI gerada."
}

# ---------------------------------------------------------------------------
# Lambda
# ---------------------------------------------------------------------------
variable "lambda_timeout" {
  type        = number
  default     = 300
  description = "Timeout da Lambda orquestradora em segundos."
}

variable "lambda_memory_size" {
  type        = number
  default     = 256
  description = "Memória da Lambda orquestradora em MB."
}

variable "log_retention_days" {
  type        = number
  default     = 30
  description = "Retenção dos logs do CloudWatch da Lambda, em dias."
}

variable "slack_notifications_enabled" {
  type        = bool
  default     = true
  description = "Se true, cria um secret no Secrets Manager para a URL do Incoming Webhook do Slack e notifica o resultado das builds. O valor do secret é preenchido manualmente após o apply."
}

# ---------------------------------------------------------------------------
# Tags (módulo finops-tags)
# ---------------------------------------------------------------------------
variable "finops_owner" {
  type        = string
  description = "Time dono do recurso (tag Owner)."
  default     = ""
}

variable "finops_env" {
  type        = string
  description = "Ambiente normalizado (tag Environment), ex.: producao ou homologacao."
  default     = ""
}

variable "finops_service" {
  type        = string
  description = "Serviço (tag Service). Se vazio, usa name_prefix."
  default     = ""
}

variable "finops_workload" {
  type        = string
  description = "Workload (tag Workload). Se vazio, usa name_prefix."
  default     = ""
}

variable "finops_cost_center" {
  type        = string
  description = "Centro de custo (tag CostCenter)."
  default     = ""
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Tags adicionais, mescladas por último (podem sobrescrever as padrão)."
}
