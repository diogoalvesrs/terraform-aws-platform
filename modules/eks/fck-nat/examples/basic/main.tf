provider "aws" {
  region = "sa-east-1"
}

variable "fck_nat_ami_owner" {
  type        = string
  description = "Conta publicadora da AMI do fck-nat (consulte a documentação oficial do projeto)."
}

module "fck_nat" {
  source = "../../"

  name             = "acme-homologacao-fck-nat"
  vpc_id           = "vpc-0a1b2c3d4e5f67890"
  vpc_cidr         = "10.20.0.0/16"
  public_subnet_id = "subnet-0a1b2c3d4e5f67890"

  # Deixe vazio enquanto as route tables ainda tiverem rota default para um NAT Gateway;
  # preencha no apply da troca.
  private_route_table_ids = [
    "rtb-0a1b2c3d4e5f67891",
    "rtb-0a1b2c3d4e5f67892",
  ]

  ami_owners = [var.fck_nat_ami_owner]

  tags = {
    Environment = "homologacao"
    Owner       = "platform-team"
    ManagedBy   = "terraform"
  }
}

output "nat_public_ip" {
  value = module.fck_nat.eip_public_ip
}
