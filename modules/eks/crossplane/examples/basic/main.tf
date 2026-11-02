provider "aws" {
  region = "sa-east-1"
}

module "crossplane_iam" {
  source = "../../"

  cluster_name = "acme-producao-eks"
  region       = "sa-east-1"
  enable_ecr   = true

  # Bucket de dados de outra conta que as roles filhas podem ler.
  datalake_read_buckets = ["acme-homologacao-data-lake"]

  assume_role_targets = [
    "arn:aws:iam::222222222222:role/acme-homologacao-orders-api-reader",
  ]

  tags = {
    Environment = "producao"
    Owner       = "platform-team"
    ManagedBy   = "terraform"
  }
}

output "crossplane_role_arn" {
  value = module.crossplane_iam.role_arn
}

output "crossplane_boundary_arn" {
  value = module.crossplane_iam.boundary_arn
}
