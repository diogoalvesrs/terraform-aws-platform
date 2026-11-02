# Rede do ambiente (VPC, subnets das camadas app e data, endpoints e zona privada),
# gerenciada na stack network.
data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-111111111111"
    key    = "environments/producao/sa-east-1/network/terraform.tfstate"
    region = "sa-east-1"
  }
}

# Topico de alertas (criptografado com KMS), gerenciado na stack monitoring.
data "terraform_remote_state" "monitoring" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-111111111111"
    key    = "environments/producao/sa-east-1/monitoring/terraform.tfstate"
    region = "sa-east-1"
  }
}
