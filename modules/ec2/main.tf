locals {
  instance_name = coalesce(var.instance_name_tag_override, var.name)

  base_tags = merge(
    { Environment = var.environment },
    var.tags,
    { ManagedBy = "terraform" }
  )
}

resource "aws_instance" "this" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = concat([aws_security_group.this.id], var.additional_security_group_ids)
  associate_public_ip_address = var.associate_public_ip_address
  source_dest_check           = var.source_dest_check
  user_data                   = var.user_data
  iam_instance_profile        = var.iam_instance_profile
  key_name                    = var.key_name

  root_block_device {
    volume_size           = var.root_volume_size
    volume_type           = var.root_volume_type
    delete_on_termination = var.root_volume_delete_on_termination
    encrypted             = var.root_volume_encrypted
    kms_key_id            = var.kms_key_id
    iops                  = var.root_volume_iops
  }

  dynamic "ebs_block_device" {
    for_each = var.ebs_block_devices
    content {
      device_name           = ebs_block_device.value.device_name
      volume_size           = ebs_block_device.value.volume_size
      volume_type           = ebs_block_device.value.volume_type
      delete_on_termination = ebs_block_device.value.delete_on_termination
      encrypted             = ebs_block_device.value.encrypted
      kms_key_id            = ebs_block_device.value.encrypted ? var.kms_key_id : null
      iops                  = ebs_block_device.value.iops
      snapshot_id           = ebs_block_device.value.snapshot_id
    }
  }

  # IMDSv2 obrigatório.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = var.metadata_hop_limit
  }

  volume_tags = merge(local.base_tags, { Name = local.instance_name })
  tags        = merge(local.base_tags, { Name = local.instance_name })

  # associate_public_ip_address: falso positivo quando a instância tem EIP associada
  #   (o provider lê true a partir do IP da ENI primária, não da configuração de launch).
  # ami: instâncias existentes não devem ser recriadas a cada AMI nova.
  # user_data: mudar exige desligar a instância; a troca deve ser feita num apply
  #   dedicado, não de carona em outra mudança.
  lifecycle {
    ignore_changes = [associate_public_ip_address, ami, user_data]
  }
}

resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  description = "Security group for ${var.name}"
  vpc_id      = var.vpc_id

  dynamic "ingress" {
    for_each = var.ingress_rules
    content {
      from_port       = ingress.value.from_port
      to_port         = ingress.value.to_port
      protocol        = ingress.value.protocol
      cidr_blocks     = ingress.value.cidr_blocks
      security_groups = ingress.value.security_groups
      description     = ingress.value.description
    }
  }

  dynamic "egress" {
    for_each = var.egress_rules
    content {
      from_port   = egress.value.from_port
      to_port     = egress.value.to_port
      protocol    = egress.value.protocol
      cidr_blocks = egress.value.cidr_blocks
      description = egress.value.description
    }
  }

  tags = merge(local.base_tags, { Name = "${var.name}-sg" })
}
