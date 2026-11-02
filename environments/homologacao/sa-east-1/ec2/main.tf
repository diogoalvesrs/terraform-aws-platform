# Instancia de operacao (ops-runner) em subnet privada, sem IP publico e sem
# SSH: o acesso e feito pelo SSM Session Manager. A tag Backup = "1" coloca os
# volumes na politica de snapshots da stack backups.

# AMI Amazon Linux 2023 (ARM) mais recente publicada pela AWS.
data "aws_ami" "al2023_arm64" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-arm64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Role da instancia com o minimo para o SSM.
data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ops_runner" {
  name               = "acme-homologacao-ops-runner"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ops_runner.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ops_runner" {
  name = "acme-homologacao-ops-runner"
  role = aws_iam_role.ops_runner.name
}

module "ops_runner" {
  source = "../../../../modules/ec2"

  name          = "acme-homologacao-ops-runner"
  environment   = var.environment
  ami_id        = data.aws_ami.al2023_arm64.id
  instance_type = var.instance_type

  # Camada app da VPC, sem IP público (a VPC não tem IGW).
  vpc_id                      = data.terraform_remote_state.network.outputs.vpc_id
  subnet_id                   = data.terraform_remote_state.network.outputs.app_subnet_ids[0]
  associate_public_ip_address = false
  key_name                    = null # sem par de chaves SSH: acesso só pelo SSM
  iam_instance_profile        = aws_iam_instance_profile.ops_runner.name
  user_data                   = file("${path.module}/user-data.sh")

  # Disco raiz criptografado; IMDSv2 obrigatorio e configurado no modulo.
  root_volume_size      = var.root_volume_size
  root_volume_type      = "gp3"
  root_volume_encrypted = true
  metadata_hop_limit    = 1

  # Sem regras de entrada: nada de SSH, o acesso é só pelo SSM Session Manager.
  # A VPC não tem endpoints ssm, ssmmessages e ec2messages (FinOps), então o
  # agente do SSM fala com a AWS pelo NAT Gateway da VPC, em HTTPS.
  ingress_rules = []
  egress_rules = [
    {
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
      description = "HTTPS para SSM, repositorios de pacotes e APIs da AWS"
    }
  ]

  tags = {
    Backup = "1"
  }
}
