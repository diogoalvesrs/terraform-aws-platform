# Cluster EKS do ambiente (nome, endpoint e CA), gerenciado na stack eks.
data "terraform_remote_state" "eks" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-222222222222"
    key    = "environments/homologacao/sa-east-1/eks/terraform.tfstate"
    region = "sa-east-1"
  }
}
