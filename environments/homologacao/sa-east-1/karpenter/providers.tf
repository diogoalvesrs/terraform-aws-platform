terraform {
  required_version = ">= 1.10" # use_lockfile no backend S3 exige 1.10+

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }
}

locals {
  # Tags aplicadas a todos os recursos da stack via default_tags.
  default_tags = {
    Environment = var.environment
    Owner       = "platform-team"
    CostCenter  = "platform"
    ManagedBy   = "terraform"
    Repository  = "terraform-aws-platform"
    Stack       = "homologacao/sa-east-1/karpenter"
  }

  eks = data.terraform_remote_state.eks.outputs
}

provider "aws" {
  region = var.aws_region

  assume_role {
    role_arn     = var.terraform_role_arn
    session_name = "terraform-homologacao-karpenter"
  }

  default_tags {
    tags = local.default_tags
  }
}

# O endpoint do EKS é só privado. O Atlantis (ou quem rodar o plan) precisa
# estar dentro da VPC do ambiente ou na rede compartilhada, que chega à VPC
# pelo peering e é liberada na porta 443 do control plane (regra
# cluster_api_from_vpc da stack eks cobre o CIDR da VPC; a rede compartilhada
# precisa de regra própria). De fora dessa rede o provider helm não alcança o
# cluster e o plan falha.
#
# O token vem do "aws eks get-token" assumindo a mesma role de execução do
# Terraform, que tem access entry de administrador no cluster.
provider "helm" {
  kubernetes = {
    host                   = local.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(local.eks.cluster_certificate_authority_data)

    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args = [
        "eks", "get-token",
        "--cluster-name", local.eks.cluster_name,
        "--region", var.aws_region,
        "--role-arn", var.terraform_role_arn,
      ]
    }
  }
}
