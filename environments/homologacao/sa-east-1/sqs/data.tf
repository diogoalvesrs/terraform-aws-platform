# Rede do ambiente (VPC, subnets das camadas app e data, endpoints e zona privada),
# gerenciada na stack network.
data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-222222222222"
    key    = "environments/homologacao/sa-east-1/network/terraform.tfstate"
    region = "sa-east-1"
  }
}

# Topico de alertas (criptografado com KMS), gerenciado na stack monitoring.
data "terraform_remote_state" "monitoring" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-222222222222"
    key    = "environments/homologacao/sa-east-1/monitoring/terraform.tfstate"
    region = "sa-east-1"
  }
}
