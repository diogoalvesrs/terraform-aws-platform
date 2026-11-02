locals {
  cluster_name    = "acme-homologacao-eks"
  cluster_version = "1.31"
}

data "aws_caller_identity" "current" {}

# Role do permission set de administrador do IAM Identity Center (SSO).
data "aws_iam_roles" "sso_admin" {
  name_regex  = "AWSReservedSSO_AdministratorAccess_.*"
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

  # Endpoint privado sempre ativo; o publico fica restrito a faixas conhecidas.
  cluster_endpoint_private_access      = true
  cluster_endpoint_public_access       = true
  cluster_endpoint_public_access_cidrs = var.endpoint_public_access_cidrs

  # Acesso ao cluster via access entries (sem aws-auth ConfigMap).
  authentication_mode                      = "API"
  enable_irsa                              = true
  enable_cluster_creator_admin_permissions = true

  access_entries = {
    sso_admin = {
      principal_arn = tolist(data.aws_iam_roles.sso_admin.arns)[0]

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

  # Addons gerenciados. Fixe addon_version por ambiente quando quiser
  # promover versoes de homologacao para producao de forma controlada.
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

  # Logs do control plane.
  cluster_enabled_log_types              = ["api", "audit", "authenticator"]
  create_cloudwatch_log_group            = true
  cloudwatch_log_group_retention_in_days = var.log_retention_days

  vpc_id     = data.terraform_remote_state.network.outputs.vpc_id
  subnet_ids = data.terraform_remote_state.network.outputs.private_subnet_ids

  eks_managed_node_groups = {
    # Nos ON_DEMAND (Graviton) reservados para addons criticos via taint.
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

    # Nos SPOT para as aplicacoes, com varios tipos para reduzir interrupcoes.
    apps = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = ["c6i.xlarge", "c6a.xlarge", "c5.xlarge", "m6i.xlarge", "m6a.xlarge"]
      capacity_type  = "SPOT"

      min_size     = var.apps_node_group.min_size
      max_size     = var.apps_node_group.max_size
      desired_size = var.apps_node_group.desired_size

      update_config = { max_unavailable_percentage = 33 }

      labels = {
        workload = "apps"
      }

      iam_role_additional_policies = {
        AmazonSSMManagedInstanceCore = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
      }

      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = 50
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }

      metadata_options = {
        http_endpoint               = "enabled"
        http_tokens                 = "required"
        http_put_response_hop_limit = 2
      }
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
resource "aws_security_group_rule" "cluster_api_from_vpc" {
  description       = "HTTPS para a API do cluster a partir da VPC"
  type              = "ingress"
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"
  cidr_blocks       = [data.terraform_remote_state.network.outputs.vpc_cidr]
  security_group_id = module.eks.cluster_security_group_id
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
  aws_region           = var.aws_region
  eks_cluster_name     = module.eks.cluster_name
  namespace            = "orders"
  service_account_name = "orders-api"

  custom_role_name   = "acme-homologacao-orders-api-irsa"
  custom_policy_name = "acme-homologacao-orders-api-irsa"
  policy_description = "Acesso do orders-api ao topico de eventos, ao segredo e ao bucket de documentos"

  # Menor privilegio: apenas os recursos do proprio servico.
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "PublishOrdersEvents"
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = "arn:aws:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:acme-homologacao-orders-events"
      },
      {
        Sid      = "ReadOwnSecret"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
        Resource = "arn:aws:secretsmanager:${var.aws_region}:${data.aws_caller_identity.current.account_id}:secret:acme/homologacao/orders-api-*"
      },
      {
        Sid      = "DocumentsBucketObjects"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = "arn:aws:s3:::acme-homologacao-orders-api-documents/*"
      },
      {
        Sid      = "DocumentsBucketList"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = "arn:aws:s3:::acme-homologacao-orders-api-documents"
      },
    ]
  })

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
