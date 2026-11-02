provider "aws" {
  region = "sa-east-1"
}

# O endpoint do EKS é privado: quem roda o Terraform precisa estar na VPC ou
# na rede compartilhada (peering) para o provider helm alcançar a API.
data "aws_eks_cluster" "this" {
  name = "acme-homologacao-eks"
}

provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.this.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)

    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.this.name, "--region", "sa-east-1"]
    }
  }
}

module "karpenter" {
  source = "../../"

  cluster_name     = data.aws_eks_cluster.this.name
  cluster_endpoint = data.aws_eks_cluster.this.endpoint
  environment      = "homologacao"

  controller_replicas = 1

  # Homologação no mínimo: só Spot, nós pequenos e teto baixo.
  node_pools = {
    apps = {
      capacity_types    = ["spot"]
      instance_cpu      = ["2", "4"]
      cpu_limit         = "8"
      memory_limit      = "32Gi"
      labels            = { workload = "apps" }
      consolidate_after = "30s"
    }
  }
}

output "node_iam_role_name" {
  value = module.karpenter.node_iam_role_name
}
