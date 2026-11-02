################################################################################
# Cluster
################################################################################

variable "cluster_name" {
  description = "Nome do cluster EKS. Também é o valor da tag karpenter.sh/discovery que seleciona as subnets e o security group dos nós."
  type        = string
}

variable "cluster_endpoint" {
  description = "Endpoint da API do cluster (settings.clusterEndpoint). Opcional: se null, o Karpenter descobre pelo eks:DescribeCluster."
  type        = string
  default     = null
}

variable "environment" {
  description = "Ambiente (producao ou homologacao)."
  type        = string

  validation {
    condition     = contains(["producao", "homologacao"], var.environment)
    error_message = "environment deve ser producao ou homologacao."
  }
}

################################################################################
# Controller
################################################################################

variable "karpenter_version" {
  description = <<-EOT
    Versão do chart e da imagem do Karpenter (sem o prefixo v). Antes de subir, e antes de cada upgrade do EKS,
    confira a matriz de compatibilidade (https://karpenter.sh/docs/upgrading/compatibility/): o EKS 1.34 pede
    Karpenter 1.6 ou mais novo. Atualize primeiro em homologação, um minor por vez.
  EOT
  type        = string
  default     = "1.14.3"

  validation {
    condition     = can(regex("^1\\.[0-9]+\\.[0-9]+$", var.karpenter_version))
    error_message = "Use uma versão 1.x.y, sem o prefixo v (ex.: 1.14.3)."
  }
}

variable "namespace" {
  description = "Namespace do controller. Precisa bater com a Pod Identity association."
  type        = string
  default     = "kube-system"
}

variable "service_account" {
  description = "Nome da ServiceAccount do controller. Precisa bater com a Pod Identity association."
  type        = string
  default     = "karpenter"
}

variable "controller_replicas" {
  description = "Réplicas do controller. 2 em produção (uma por nó do node group system); 1 basta em homologação."
  type        = number
  default     = 2

  validation {
    condition     = var.controller_replicas >= 1
    error_message = "Use pelo menos 1 réplica."
  }
}

variable "controller_resources" {
  description = "Requests e limits do controller. O consumo de memória cresce com a quantidade de tipos de instância avaliados."
  type = object({
    cpu_request    = string
    memory_request = string
    cpu_limit      = optional(string)
    memory_limit   = string
  })
  default = {
    cpu_request    = "500m"
    memory_request = "1Gi"
    memory_limit   = "1Gi"
  }
}

variable "controller_node_selector" {
  description = "nodeSelector do controller. O controller roda nos nós do node group system, nunca em nós que ele mesmo criou."
  type        = map(string)
  default = {
    workload = "system"
  }
}

variable "controller_tolerations" {
  description = "Tolerations do controller, para aceitar o taint dos nós do node group system."
  type = list(object({
    key      = string
    operator = string
    value    = optional(string)
    effect   = optional(string)
  }))
  default = [
    {
      key      = "CriticalAddonsOnly"
      operator = "Exists"
      effect   = "NoSchedule"
    },
  ]
}

variable "helm_timeout" {
  description = "Tempo máximo (segundos) de espera de cada release Helm."
  type        = number
  default     = 600
}

################################################################################
# Nós (EC2NodeClass)
################################################################################

variable "node_iam_role_additional_policies" {
  description = "Policies extras na role dos nós, além das que o submódulo já anexa (worker, CNI e ECR)."
  type        = map(string)
  default = {
    AmazonSSMManagedInstanceCore = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  }
}

variable "node_class_name" {
  description = "Nome do EC2NodeClass referenciado pelos NodePools."
  type        = string
  default     = "default"
}

variable "ami_alias" {
  description = "Alias da AMI do EC2NodeClass. al2023@latest acompanha a AMI mais nova; produção deve fixar a versão (al2023@v<data>) e promovê-la depois de validar em homologação."
  type        = string
  default     = "al2023@latest"

  validation {
    condition     = startswith(var.ami_alias, "al2023@")
    error_message = "O módulo usa Amazon Linux 2023: informe al2023@latest ou al2023@v<data>."
  }
}

variable "node_volume_size" {
  description = "Tamanho do disco raiz (gp3 criptografado) dos nós, no formato do Kubernetes (ex.: 50Gi)."
  type        = string
  default     = "50Gi"
}

variable "node_tags" {
  description = "Tags extras das instâncias lançadas pelo Karpenter (somadas às tags FinOps)."
  type        = map(string)
  default     = {}
}

################################################################################
# NodePools
################################################################################

variable "node_pools" {
  description = <<-EOT
    NodePools por nome. Com capacity_types ["spot", "on-demand"], o Karpenter prefere Spot e usa on-demand
    automaticamente quando falta capacidade Spot. instance_generation_greater_than 5 deixa só a 6ª geração em
    diante. cpu_limit e memory_limit são o teto da soma dos nós do pool (proteção de custo).
  EOT
  type = map(object({
    capacity_types                   = optional(list(string), ["spot", "on-demand"])
    architectures                    = optional(list(string), ["amd64"])
    instance_categories              = optional(list(string), ["c", "m"])
    instance_generation_greater_than = optional(number, 5)
    instance_cpu                     = optional(list(string), [])
    cpu_limit                        = string
    memory_limit                     = string
    labels                           = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = optional(string)
      effect = string
    })), [])
    expire_after             = optional(string, "720h")
    termination_grace_period = optional(string)
    consolidation_policy     = optional(string, "WhenEmptyOrUnderutilized")
    consolidate_after        = optional(string, "5m")
    disruption_budgets = optional(list(object({
      nodes    = string
      reasons  = optional(list(string))
      schedule = optional(string)
      duration = optional(string)
    })), [{ nodes = "10%" }])
    weight = optional(number)
  }))

  validation {
    condition = alltrue([
      for np in values(var.node_pools) :
      length(np.capacity_types) > 0 && alltrue([for c in np.capacity_types : contains(["spot", "on-demand", "reserved"], c)])
    ])
    error_message = "capacity_types aceita spot, on-demand e reserved, e não pode ser vazio."
  }

  validation {
    condition = alltrue([
      for np in values(var.node_pools) : contains(["WhenEmpty", "WhenEmptyOrUnderutilized"], np.consolidation_policy)
    ])
    error_message = "consolidation_policy deve ser WhenEmpty ou WhenEmptyOrUnderutilized."
  }

  validation {
    condition = alltrue([
      for np in values(var.node_pools) : alltrue([for a in np.architectures : contains(["amd64", "arm64"], a)])
    ])
    error_message = "architectures aceita amd64 e arm64."
  }
}

################################################################################
# Fila de interrupção
################################################################################

variable "enable_spot_termination" {
  description = "Cria a fila SQS e as regras do EventBridge (interrupção Spot, rebalance, health e mudança de estado), para o Karpenter drenar o nó antes de a AWS retomá-lo."
  type        = bool
  default     = true
}

################################################################################
# Tags
################################################################################

variable "finops_owner" {
  description = "Time dono (tag Owner)."
  type        = string
  default     = "platform-team"
}

variable "finops_env" {
  description = "Ambiente normalizado (tag Environment). Se vazio, deriva de environment."
  type        = string
  default     = ""
}

variable "finops_service" {
  description = "Serviço (tag Service)."
  type        = string
  default     = "karpenter"
}

variable "finops_workload" {
  description = "Workload (tag Workload)."
  type        = string
  default     = "eks"
}

variable "finops_cost_center" {
  description = "Centro de custo (tag CostCenter)."
  type        = string
  default     = "platform"
}

variable "tags" {
  description = "Tags adicionais dos recursos AWS e das instâncias lançadas."
  type        = map(string)
  default     = {}
}
