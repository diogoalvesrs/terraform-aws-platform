# Karpenter do cluster de homologação: cria os nós das aplicações sob demanda,
# no lugar do antigo node group "apps". O node group "system" (ON_DEMAND, 1 nó)
# continua na stack eks e hospeda o controller.
#
# Ordem de apply: network (tag das subnets) e eks (tag do security group dos
# nós e outputs) antes desta stack. Homologação recebe as versões novas do
# Karpenter e da AMI antes de produção.

module "karpenter" {
  source = "../../../../modules/karpenter"

  cluster_name     = local.eks.cluster_name
  cluster_endpoint = local.eks.cluster_endpoint
  environment      = var.environment

  # EKS 1.34 pede Karpenter 1.6 ou mais novo. Conferir a matriz de
  # compatibilidade antes de cada upgrade do Karpenter ou do EKS.
  karpenter_version = var.karpenter_version

  # Homologação no mínimo: 1 réplica, no único nó do node group system.
  controller_replicas = 1
  controller_resources = {
    cpu_request    = "250m"
    memory_request = "768Mi"
    memory_limit   = "768Mi"
  }

  ami_alias        = "al2023@latest"
  node_volume_size = "30Gi"

  node_pools = {
    apps = {
      # Só Spot: se faltar capacidade, os pods esperam. Aceitável em testes.
      capacity_types = ["spot"]
      architectures  = ["amd64"]

      # Mesma arquitetura de produção, em tamanhos menores (2 e 4 vCPUs).
      instance_categories              = ["c", "m"]
      instance_generation_greater_than = 5
      instance_cpu                     = ["2", "4"]

      labels = {
        workload = "apps"
      }

      # Teto baixo de custo para o pool inteiro.
      cpu_limit    = "8"
      memory_limit = "32Gi"

      expire_after = "720h"

      # Consolidação agressiva: nós vazios ou subutilizados saem depois de 30s.
      consolidation_policy = "WhenEmptyOrUnderutilized"
      consolidate_after    = "30s"
      disruption_budgets = [
        { nodes = "50%" },
      ]
    }
  }

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_cost_center = var.finops_cost_center
}
