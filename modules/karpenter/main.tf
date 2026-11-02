# Karpenter no EKS: IAM (controller com Pod Identity e role dos nós), fila SQS
# de interrupção com as regras do EventBridge, o controller por Helm e o
# EC2NodeClass e os NodePools por um chart local (charts/karpenter-nodepools).
#
# Os CRDs do Karpenter só existem depois do apply, por isso EC2NodeClass e
# NodePool vão num chart Helm e não em kubernetes_manifest, que exige os CRDs
# já no plan.

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = "karpenter"
}

locals {
  tags = merge(module.finops_tags.tags, var.tags)

  region     = data.aws_region.current.name
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  chart_repository = "oci://public.ecr.aws/karpenter"
}

################################################################################
# IAM, fila de interrupção e regras do EventBridge
################################################################################
module "karpenter" {
  source  = "terraform-aws-modules/eks/aws//modules/karpenter"
  version = "~> 20.0"

  cluster_name = var.cluster_name

  # Controller com Pod Identity (o addon eks-pod-identity-agent já roda no
  # cluster). A association liga a role à ServiceAccount do controller.
  enable_pod_identity             = true
  create_pod_identity_association = true
  namespace                       = var.namespace
  service_account                 = var.service_account

  # Policy do controller no formato do Karpenter 1.x.
  enable_v1_permissions = true

  # O submódulo 20.x é anterior a algumas permissões que as versões 1.x mais
  # novas usam (reservas de capacidade, placement groups, zonal shift e
  # listagem de instance profiles). Elas entram aqui, com o mesmo escopo da
  # policy de referência do Karpenter.
  iam_policy_statements = [
    {
      sid       = "AllowRegionalReadActionsExtra"
      actions   = ["ec2:DescribeCapacityReservations", "ec2:DescribeInstanceStatus", "ec2:DescribePlacementGroups"]
      resources = ["*"]
      conditions = [{
        test     = "StringEquals"
        variable = "aws:RequestedRegion"
        values   = [local.region]
      }]
    },
    {
      sid       = "AllowScopedPlacementGroupLaunch"
      actions   = ["ec2:RunInstances", "ec2:CreateFleet"]
      resources = ["arn:${local.partition}:ec2:${local.region}:*:placement-group/*"]
    },
    {
      sid       = "AllowUnscopedInstanceProfileListAction"
      actions   = ["iam:ListInstanceProfiles"]
      resources = ["*"]
    },
    {
      sid       = "AllowZonalShiftStatusReadOnly"
      actions   = ["arc-zonal-shift:GetManagedResource"]
      resources = ["*"]
      conditions = [{
        test     = "StringEquals"
        variable = "arc-zonal-shift:ResourceIdentifier"
        values   = ["arn:${local.partition}:eks:${local.region}:${local.account_id}:cluster/${var.cluster_name}"]
      }]
    },
  ]

  iam_role_name            = "${var.cluster_name}-karpenter-controller"
  iam_role_use_name_prefix = false
  iam_policy_name          = "${var.cluster_name}-karpenter-controller"

  # Role dos nós lançados pelo Karpenter, com access entry EC2_LINUX no
  # cluster (authentication_mode API, sem aws-auth).
  create_node_iam_role              = true
  node_iam_role_name                = "${var.cluster_name}-karpenter-node"
  node_iam_role_use_name_prefix     = false
  node_iam_role_additional_policies = var.node_iam_role_additional_policies
  create_access_entry               = true

  # Fila SQS de interrupção e regras do EventBridge: aviso de interrupção Spot
  # (2 minutos), rebalance, eventos de saúde e mudança de estado da instância.
  enable_spot_termination   = var.enable_spot_termination
  queue_name                = "${var.cluster_name}-karpenter"
  queue_managed_sse_enabled = true
  rule_name_prefix          = "karpenter"

  tags = local.tags
}

################################################################################
# CRDs
################################################################################
# Chart separado para os CRDs: o Helm não atualiza CRDs da pasta crds/ de um
# chart já instalado, então um upgrade do controller sem este release deixaria
# os CRDs na versão antiga.
resource "helm_release" "crd" {
  name       = "karpenter-crd"
  namespace  = var.namespace
  repository = local.chart_repository
  chart      = "karpenter-crd"
  version    = var.karpenter_version
  timeout    = var.helm_timeout
  wait       = true
}

################################################################################
# Controller
################################################################################
resource "helm_release" "karpenter" {
  name       = "karpenter"
  namespace  = var.namespace
  repository = local.chart_repository
  chart      = "karpenter"
  version    = var.karpenter_version
  timeout    = var.helm_timeout
  wait       = true

  # Os CRDs vêm do release karpenter-crd.
  skip_crds = true

  values = [yamlencode({
    settings = merge(
      {
        clusterName       = var.cluster_name
        interruptionQueue = var.enable_spot_termination ? module.karpenter.queue_name : ""
      },
      var.cluster_endpoint == null ? {} : { clusterEndpoint = var.cluster_endpoint },
    )

    # Credenciais pela Pod Identity association: a ServiceAccount não leva a
    # annotation do IRSA.
    serviceAccount = {
      create = true
      name   = var.service_account
    }

    replicas = var.controller_replicas

    # O controller fica nos nós do node group system (gerenciado pelo EKS),
    # para nunca depender de um nó que ele mesmo criou ou vai remover.
    nodeSelector = var.controller_node_selector
    tolerations  = [for t in var.controller_tolerations : { for k, v in t : k => v if v != null }]

    controller = {
      resources = {
        requests = {
          cpu    = var.controller_resources.cpu_request
          memory = var.controller_resources.memory_request
        }
        limits = merge(
          { memory = var.controller_resources.memory_limit },
          var.controller_resources.cpu_limit == null ? {} : { cpu = var.controller_resources.cpu_limit },
        )
      }
    }
  })]

  depends_on = [
    helm_release.crd,
    module.karpenter,
  ]
}

################################################################################
# EC2NodeClass e NodePools (chart local)
################################################################################
locals {
  chart_dir = "${path.module}/charts/karpenter-nodepools"

  node_pools_values = {
    clusterName = var.cluster_name

    # O provider helm não percebe mudança nos templates de um chart local se a
    # versão do Chart.yaml não mudar. O hash dos arquivos entra nos values para
    # qualquer edição no chart aparecer no plan.
    chartChecksum = sha1(join("", [for f in sort(fileset(local.chart_dir, "**")) : filesha1("${local.chart_dir}/${f}")]))

    ec2NodeClass = {
      name     = var.node_class_name
      role     = module.karpenter.node_iam_role_name
      amiAlias = var.ami_alias

      metadataOptions = {
        httpEndpoint            = "enabled"
        httpProtocolIPv6        = "disabled"
        httpPutResponseHopLimit = 1
        httpTokens              = "required"
      }

      blockDevice = {
        deviceName          = "/dev/xvda"
        volumeSize          = var.node_volume_size
        volumeType          = "gp3"
        encrypted           = true
        deleteOnTermination = true
      }

      # O default_tags do provider aws não alcança as instâncias criadas pelo
      # Karpenter: as tags FinOps vão no EC2NodeClass para o custo dos nós
      # continuar separado por ambiente, dono e centro de custo.
      tags = merge(local.tags, var.node_tags)
    }

    nodePools = [
      for name, np in var.node_pools : { for k, v in {
        name                          = name
        weight                        = np.weight
        capacityTypes                 = np.capacity_types
        architectures                 = np.architectures
        instanceCategories            = np.instance_categories
        instanceGenerationGreaterThan = tostring(np.instance_generation_greater_than)
        instanceCpu                   = np.instance_cpu
        labels                        = np.labels
        taints                        = [for t in np.taints : { for tk, tv in t : tk => tv if tv != null }]
        expireAfter                   = np.expire_after
        terminationGracePeriod        = np.termination_grace_period
        limits = {
          cpu    = np.cpu_limit
          memory = np.memory_limit
        }
        disruption = {
          consolidationPolicy = np.consolidation_policy
          consolidateAfter    = np.consolidate_after
          budgets             = [for b in np.disruption_budgets : { for bk, bv in b : bk => bv if bv != null }]
        }
      } : k => v if v != null }
    ]
  }
}

resource "helm_release" "node_pools" {
  name      = "karpenter-nodepools"
  namespace = var.namespace
  chart     = local.chart_dir
  timeout   = var.helm_timeout
  wait      = true

  values = [yamlencode(local.node_pools_values)]

  depends_on = [helm_release.karpenter]
}
