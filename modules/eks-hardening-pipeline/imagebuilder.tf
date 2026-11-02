# ---------------------------------------------------------------------------
# Component: baixa scripts/hardening.sh do S3, executa e valida. O objeto no S3
# é publicado por este módulo (aws_s3_object.hardening_script). Mudar o script
# não exige bump de var.component_version: a Lambda reconstrói pela tag script-md5.
# ---------------------------------------------------------------------------
resource "aws_imagebuilder_component" "pci_hardening" {
  name     = "${local.name}-pci-hardening"
  platform = "Linux"
  version  = var.component_version

  data = templatefile("${path.module}/components/pci-hardening.yaml.tftpl", {
    bucket           = local.bucket_id
    key              = local.script_key
    trusted_cidrs    = join(" ", var.trusted_cidrs)
    log_group_prefix = var.cloudwatch_log_group_prefix
  })

  tags = local.tags

  # Cria a versão nova e atualiza a Lambda ANTES de apagar a anterior. A anterior
  # só pode ser apagada quando nenhuma recipe a referencia; a Lambda remove as
  # recipes superadas ao criar uma nova (cleanup_superseded_recipes).
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_imagebuilder_infrastructure_configuration" "this" {
  name                          = local.name
  instance_profile_name         = aws_iam_instance_profile.build_instance.name
  instance_types                = var.build_instance_types
  subnet_id                     = var.build_subnet_id
  security_group_ids            = var.build_security_group_ids
  terminate_instance_on_failure = var.terminate_instance_on_failure

  instance_metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  logging {
    s3_logs {
      s3_bucket_name = local.bucket_id
      s3_key_prefix  = "image-builder-logs"
    }
  }

  tags = local.tags
}

# Não há distribution configuration estática: o nome da AMI precisa embutir a
# versão do EKS (ex.: "eks-hardening-pipeline-eks-1.31-<data>"), conhecida só em
# runtime. A Lambda cria ou reaproveita uma distribution configuration por versão
# (ensure_distribution_config em lambda/orchestrator.py), usando kms_key_arn e as
# tags recebidas por variável de ambiente.
