# Cluster EKS do ambiente (nome, endpoint e CA), gerenciado na stack eks.
data "terraform_remote_state" "eks" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-111111111111"
    key    = "environments/producao/sa-east-1/eks/terraform.tfstate"
    region = "sa-east-1"
  }
}
