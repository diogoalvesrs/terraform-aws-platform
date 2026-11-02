locals {
  cluster_name = "acme-producao-eks"

  # 1.31 saiu do suporte estendido. Promoção de versão: homologação primeiro,
  # um minor por vez (1.31, 1.32, 1.33, 1.34), validando addons e workloads em
  # cada passo antes de repetir em produção.
  cluster_version = "1.34"

  # Role de acesso do SSO ao cluster: usa o ARN informado na variável ou, na
  # falta dele, a role provisionada pelo permission set PlatformOperator. Se
  # nenhuma existir (ou houver mais de uma), a access entry não é criada e o
  # plan segue sem erro.
  sso_access_role_arn = var.sso_access_role_arn != null ? var.sso_access_role_arn : try(one(data.aws_iam_roles.sso_access.arns), null)

  sso_access_entry = local.sso_access_role_arn == null ? {} : {
    sso_access = {
      principal_arn = local.sso_access_role_arn

      policy_associations = {
        cluster_admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }
}

data "aws_caller_identity" "current" {}

# Role provisionada pelo permission set PlatformOperator (stack management/sso).
# Lista vazia não é erro: o caso é tratado em local.sso_access_role_arn.
data "aws_iam_roles" "sso_access" {
  name_regex  = "AWSReservedSSO_PlatformOperator_.*"
  path_prefix = "/aws-reserved/sso.amazonaws.com/"
}

################################################################################
# Cluster
################################################################################
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = local.cluster_name
  cluster_version = local.cluster_version

  # API do cluster só pelo endpoint privado (nenhum acesso pela internet).
  # O Atlantis, a CI e a VPN chegam pela rede compartilhada (peering): regra
  # cluster_api_from_shared_network abaixo. De dentro da VPC: cluster_api_from_vpc.
  cluster_endpoint_private_access = true
  cluster_endpoint_public_access  = false

  # Acesso ao cluster via access entries (sem aws-auth ConfigMap).
  authentication_mode = "API"
  enable_irsa         = true

  # Sem admin implícito para quem criou o cluster: o acesso de administrador da
  # role de execução do Terraform fica declarado abaixo, visível no código e no
  # plan, e não depende de qual identidade rodou o primeiro apply.
  enable_cluster_creator_admin_permissions = false

  access_entries = merge(
    {
      terraform_execution = {
        principal_arn = var.terraform_role_arn

        policy_associations = {
          cluster_admin = {
            policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
            access_scope = {
              type = "cluster"
            }
          }
        }
      }
    },
    local.sso_access_entry
  )

  # Addons gerenciados. Em produção, troque most_recent por addon_version com a
  # versão já validada em homologação (aws eks describe-addon --cluster-name
  # acme-homologacao-eks), para que um addon novo nunca chegue primeiro aqui.
  cluster_addons = {
    coredns = {
      most_recent                 = true
      resolve_conflicts_on_update = "PRESERVE"
    }
    kube-proxy = {
      most_recent                 = true
      resolve_conflicts_on_update = "PRESERVE"
    }
    vpc-cni = {
      most_recent                 = true
      before_compute              = true
      resolve_conflicts_on_update = "PRESERVE"
      configuration_values = jsonencode({
        enableNetworkPolicy = "true"
      })
    }
    eks-pod-identity-agent = {
      most_recent                 = true
      resolve_conflicts_on_update = "PRESERVE"
    }
    aws-ebs-csi-driver = {
      most_recent                 = true
      resolve_conflicts_on_update = "PRESERVE"
      service_account_role_arn    = module.ebs_csi_irsa_role.iam_role_arn
    }
  }

  # Logs do control plane: só audit (quem fez o quê na API do Kubernetes) e
  # authenticator (quem entrou com qual identidade IAM), o que cobre o rastreio.
  # api, controllerManager e scheduler ficam de fora: geram muito volume de
  # ingestão no CloudWatch e servem mais para depuração. Retenção de 90 dias.
  cluster_enabled_log_types              = ["audit", "authenticator"]
  create_cloudwatch_log_group            = true
  cloudwatch_log_group_retention_in_days = var.log_retention_days

  # Control plane e nós na camada app da VPC (subnets privadas).
  # O pull de imagens vai pelos endpoints ecr.api e ecr.dkr, as camadas pelo
  # endpoint de gateway do S3 (gratuito) e o IRSA pelo endpoint sts, em 2 zonas:
  # se a zona do NAT único cair, os nós das outras zonas seguem baixando imagens
  # e os pods seguem obtendo credenciais. Logs e outras APIs (ex.: ec2, ssm,
  # eks-auth) saem pelo NAT Gateway único da VPC, sem endpoints extras, por custo.
  vpc_id                   = data.terraform_remote_state.network.outputs.vpc_id
  subnet_ids               = data.terraform_remote_state.network.outputs.app_subnet_ids
  control_plane_subnet_ids = data.terraform_remote_state.network.outputs.app_subnet_ids

  # Tag de descoberta do Karpenter só no security group dos nós (não no do
  # cluster): o EC2NodeClass seleciona por karpenter.sh/discovery = nome do
  # cluster, e os nós do Karpenter ficam com as mesmas regras dos nós system.
  node_security_group_tags = {
    "karpenter.sh/discovery" = local.cluster_name
  }

  # Só o node group system fica no EKS. As aplicações rodam em nós criados pelo
  # Karpenter (stack karpenter), que escolhe tipo e tamanho por demanda,
  # prefere Spot e remove nós ociosos.
  eks_managed_node_groups = {
    # Nós ON_DEMAND (Graviton), pequenos e estáveis, para os addons (CoreDNS,
    # EBS CSI, Pod Identity) e o controller do Karpenter, que não pode rodar em
    # nó criado por ele mesmo. O node group usa as subnets app das 3 zonas e o
    # Auto Scaling distribui os nós entre elas (em produção, 2 nós em zonas
    # diferentes).
    #
    # Taint CriticalAddonsOnly: só entra aqui quem tolera o taint. CoreDNS,
    # EBS CSI controller e Karpenter já trazem essa toleration por padrão, e os
    # DaemonSets (vpc-cni, kube-proxy, pod identity agent) toleram todos os
    # taints. As aplicações não toleram e vão para os nós do Karpenter.
    system = {
      ami_type       = "AL2023_ARM_64_STANDARD"
      instance_types = ["t4g.medium", "t4g.large", "m7g.large"]
      capacity_type  = "ON_DEMAND"

      min_size     = var.system_node_group.min_size
      max_size     = var.system_node_group.max_size
      desired_size = var.system_node_group.desired_size

      update_config      = { max_unavailable = 1 }
      node_repair_config = { enabled = true }

      labels = {
        workload = "system"
      }

      taints = {
        critical_addons_only = {
          key    = "CriticalAddonsOnly"
          value  = "true"
          effect = "NO_SCHEDULE"
        }
      }

      iam_role_additional_policies = {
        AmazonSSMManagedInstanceCore = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
      }

      # Launch template proprio (disco criptografado e IMDSv2), definido abaixo.
      create_launch_template     = false
      use_custom_launch_template = true
      launch_template_id         = aws_launch_template.system.id
      launch_template_version    = aws_launch_template.system.latest_version
    }
  }
}

################################################################################
# Launch template dos nos de sistema
################################################################################
resource "aws_launch_template" "system" {
  name_prefix            = "${local.cluster_name}-system-"
  update_default_version = true
  vpc_security_group_ids = [module.eks.node_security_group_id]

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 30
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  # IMDSv2 obrigatorio; hop limit 2 para pods que ainda leem o IMDS.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "enabled"
  }

  tag_specifications {
    resource_type = "instance"

    tags = {
      Name = "${local.cluster_name}-system"
    }
  }
}

################################################################################
# Acesso ao endpoint privado a partir da VPC (ex.: runners de CI e VPN)
################################################################################
# Uma regra por recurso (aws_vpc_security_group_ingress_rule), no lugar do
# legado aws_security_group_rule. Na migração a regra antiga é removida e a nova
# criada no mesmo apply: planeje a janela, pois o acesso à API a partir da VPC
# pode falhar por alguns segundos.
resource "aws_vpc_security_group_ingress_rule" "cluster_api_from_vpc" {
  description       = "HTTPS para a API do cluster a partir da VPC"
  security_group_id = module.eks.cluster_security_group_id
  cidr_ipv4         = data.terraform_remote_state.network.outputs.vpc_cidr
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

# Atlantis, CI e VPN ficam na rede compartilhada e chegam pelo peering.
resource "aws_vpc_security_group_ingress_rule" "cluster_api_from_shared_network" {
  description       = "HTTPS para a API do cluster a partir da rede compartilhada (peering)"
  security_group_id = module.eks.cluster_security_group_id
  cidr_ipv4         = var.shared_network_cidr
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

################################################################################
# IRSA do EBS CSI Driver
################################################################################
module "ebs_csi_irsa_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name             = "${local.cluster_name}-ebs-csi-controller"
  attach_ebs_csi_policy = true

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:ebs-csi-controller-sa"]
    }
  }
}

################################################################################
# IRSA do orders-api (exemplo de role por servico)
################################################################################
module "orders_api_irsa" {
  source = "../../../../modules/irsa"

  name                 = "orders-api"
  environment          = var.environment
  eks_cluster_name     = module.eks.cluster_name
  namespace            = "orders"
  service_account_name = "orders-api"

  custom_role_name   = "acme-producao-orders-api-irsa"
  custom_policy_name = "acme-producao-orders-api-irsa"
  policy_description = "Acesso do orders-api ao topico de eventos, ao segredo e ao bucket de documentos"

  # Menor privilegio: apenas os recursos do proprio servico.
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "PublishOrdersEvents"
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = "arn:aws:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:acme-producao-orders-events"
      },
      {
        Sid      = "ReadOwnSecret"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
        Resource = "arn:aws:secretsmanager:${var.aws_region}:${data.aws_caller_identity.current.account_id}:secret:acme/producao/orders-api-*"
      },
      {
        Sid      = "DocumentsBucketObjects"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = "arn:aws:s3:::acme-producao-orders-api-documents/*"
      },
      {
        Sid      = "DocumentsBucketList"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = "arn:aws:s3:::acme-producao-orders-api-documents"
      },
    ]
  })

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
