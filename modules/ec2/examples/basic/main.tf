provider "aws" {
  region = "sa-east-1"
}

module "finops_tags" {
  source = "../../../finops-tags"

  raw_environment = "homologacao"
  identifier      = "payments-worker"
}

module "payments_worker" {
  source = "../../"

  name          = "acme-homologacao-payments-worker"
  environment   = "homologacao"
  ami_id        = "ami-0a1b2c3d4e5f67890"
  instance_type = "t3a.medium"
  subnet_id     = "subnet-0a1b2c3d4e5f67890"
  vpc_id        = "vpc-0a1b2c3d4e5f67890"

  # Acesso operacional via SSM Session Manager, sem key pair.
  iam_instance_profile = "acme-homologacao-ec2-ssm"

  user_data = <<-EOT
    #!/bin/bash
    set -euo pipefail
    dnf update -y
    timedatectl set-timezone America/Sao_Paulo
  EOT

  root_volume_size = 30

  ebs_block_devices = [
    {
      device_name = "/dev/xvdb"
      volume_size = 50
    }
  ]

  ingress_rules = [
    {
      from_port   = 8080
      to_port     = 8080
      protocol    = "tcp"
      cidr_blocks = ["10.20.0.0/16"]
      description = "HTTP interno a partir da VPC de homologacao"
    }
  ]

  tags = module.finops_tags.tags
}

output "instance_id" {
  value = module.payments_worker.instance_id
}
