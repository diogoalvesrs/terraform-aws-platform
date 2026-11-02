# Karpenter do cluster de produção: cria os nós das aplicações sob demanda,
# no lugar do antigo node group "apps". O node group "system" (ON_DEMAND)
# continua na stack eks e hospeda o controller.
#
# Ordem de apply: network (tag das subnets) e eks (tag do security group dos
# nós e outputs) antes desta stack.

module "karpenter" {
  source = "../../../../modules/karpenter"

  cluster_name     = local.eks.cluster_name
  cluster_endpoint = local.eks.cluster_endpoint
  environment      = var.environment

  # EKS 1.34 pede Karpenter 1.6 ou mais novo. Conferir a matriz de
  # compatibilidade antes de cada upgrade do Karpenter ou do EKS.
  karpenter_version = var.karpenter_version

  # Duas réplicas (líder e reserva), uma em cada nó do node group system.
  controller_replicas = 2
  controller_resources = {
    cpu_request    = "500m"
    memory_request = "1Gi"
    memory_limit   = "1Gi"
  }

  # al2023@latest só para começar. Em produção, fixe a versão validada em
  # homologação (ex.: al2023@v<data>), para uma AMI nova não chegar primeiro aqui.
  ami_alias        = "al2023@latest"
  node_volume_size = "50Gi"

  node_pools = {
    apps = {
      # Spot preferido, com fallback automático para on-demand quando faltar
      # capacidade Spot: as aplicações não ficam sem nó por falta de Spot.
      capacity_types = ["spot", "on-demand"]
      architectures  = ["amd64"]

      # Famílias c e m de 6ª geração em diante, de 4 a 16 vCPUs: muitos tipos
      # aumentam a chance de Spot disponível e barato; o piso de 4 vCPUs evita
      # nós pequenos demais (DaemonSets pesam mais em proporção) e o teto de 16
      # limita quantos pods caem juntos numa interrupção.
      instance_categories              = ["c", "m"]
      instance_generation_greater_than = 5
      instance_cpu                     = ["4", "8", "16"]

      # Mesmo label do antigo node group apps: os nodeSelector das aplicações
      # continuam valendo.
      labels = {
        workload = "apps"
      }

      # Teto de custo: soma de vCPU e memória de todos os nós do pool
      # (o node group apps chegava a 12 nós de 4 vCPUs = 48 vCPUs).
      cpu_limit    = "64"
      memory_limit = "256Gi"

      # Nós renovados a cada 30 dias (AMI e patches em dia). O grace period
      # limita quanto tempo um PDB pode segurar a drenagem.
      expire_after             = "720h"
      termination_grace_period = "24h"

      # Consolidação: remove nós vazios e troca nós subutilizados por menores
      # depois de 5 minutos estáveis, mexendo em no máximo 10% dos nós por vez.
      consolidation_policy = "WhenEmptyOrUnderutilized"
      consolidate_after    = "5m"
      disruption_budgets = [
        { nodes = "10%" },
      ]
    }
  }

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_cost_center = var.finops_cost_center
}
