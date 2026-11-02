data "aws_ami" "fck_nat" {
  most_recent = true
  owners      = var.ami_owners

  filter {
    name   = "name"
    values = [var.ami_name_filter]
  }

  filter {
    name   = "architecture"
    values = [var.ami_architecture]
  }
}

locals {
  tags = merge(var.tags, { Name = var.name })
}

resource "aws_security_group" "fck_nat" {
  name_prefix = "${var.name}-"
  description = "fck-nat NAT instance: allow VPC ingress, all egress"
  vpc_id      = var.vpc_id

  ingress {
    description = "Todo o trafego da VPC (saida das subnets privadas via NAT)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "Saida para a internet"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = local.tags

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_instance" "fck_nat" {
  ami                         = data.aws_ami.fck_nat.id
  instance_type               = var.instance_type
  subnet_id                   = var.public_subnet_id
  associate_public_ip_address = true
  source_dest_check           = false # obrigatório para a instância rotear tráfego de terceiros
  vpc_security_group_ids      = [aws_security_group.fck_nat.id]
  iam_instance_profile        = var.iam_instance_profile

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    encrypted = true
  }

  tags = local.tags

  # Uma AMI nova publicada não deve recriar o NAT (derrubaria a saída das subnets privadas).
  lifecycle {
    ignore_changes = [ami]
  }
}

# Elastic IP: IP de saída estável (para liberar em allowlists de terceiros).
resource "aws_eip" "fck_nat" {
  count = var.existing_eip_allocation_id == null ? 1 : 0

  domain   = "vpc"
  instance = aws_instance.fck_nat.id
  tags     = local.tags
}

# Alternativa: reaproveitar um EIP já existente (ex.: IP já liberado em parceiros).
resource "aws_eip_association" "existing" {
  count = var.existing_eip_allocation_id == null ? 0 : 1

  allocation_id        = var.existing_eip_allocation_id
  network_interface_id = aws_instance.fck_nat.primary_network_interface_id
  private_ip_address   = aws_instance.fck_nat.private_ip
}

# Rotas default das subnets privadas apontando para a ENI do fck-nat.
resource "aws_route" "fck_nat" {
  count = length(var.private_route_table_ids)

  route_table_id         = var.private_route_table_ids[count.index]
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = aws_instance.fck_nat.primary_network_interface_id

  depends_on = [aws_eip.fck_nat, aws_eip_association.existing]
}
