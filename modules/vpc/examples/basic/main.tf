provider "aws" {
  region = "sa-east-1"
}

# Homologação econômica: nenhum endpoint de interface (tudo sai pelo NAT único),
# flow logs só do tráfego rejeitado e retenção curta.
module "vpc" {
  source = "../../"

  name               = "acme-homologacao"
  environment        = "homologacao"
  cidr_block         = "10.20.0.0/16"
  availability_zones = ["sa-east-1a", "sa-east-1b"]

  flow_logs_traffic_type   = "REJECT"
  flow_logs_retention_days = 30
}

output "app_subnet_ids" {
  value = module.vpc.app_subnet_ids
}

output "data_subnet_ids" {
  value = module.vpc.data_subnet_ids
}
