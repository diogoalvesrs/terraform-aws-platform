data "aws_caller_identity" "current" {}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.name_prefix
}

locals {
  name = "${var.name_prefix}-${var.eks_cluster_name}"

  tags = merge(
    {
      Name      = local.name
      hardening = "cis"
      # Marca da esteira: as permissões de tag e exclusão da Lambda dependem dela.
      pipeline = var.name_prefix
    },
    module.finops_tags.tags,
    var.tags
  )

  script_key = "scripts/hardening.sh"
}

# ---------------------------------------------------------------------------
# Bucket de artefatos (script de hardening e logs do Image Builder)
# ---------------------------------------------------------------------------
module "artifacts_bucket" {
  source = "../s3"
  count  = var.create_bucket ? 1 : 0

  bucket_name = var.artifacts_bucket_name
  environment = var.finops_env

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center

  versioning_enabled = true
  tags               = local.tags
}

data "aws_s3_bucket" "existing" {
  count  = var.create_bucket ? 0 : 1
  bucket = var.artifacts_bucket_name
}

locals {
  bucket_id  = var.create_bucket ? module.artifacts_bucket[0].bucket_id : data.aws_s3_bucket.existing[0].id
  bucket_arn = var.create_bucket ? module.artifacts_bucket[0].bucket_arn : data.aws_s3_bucket.existing[0].arn
}

# O script de hardening é versionado neste módulo (scripts/hardening.sh) e
# publicado no bucket pelo próprio apply, sem upload manual. Mudanças no script
# entram por merge request. A Lambda compara o md5 do script com a tag
# script-md5 da última AMI e reconstrói sozinha quando ele muda.
resource "aws_s3_object" "hardening_script" {
  bucket = local.bucket_id
  key    = local.script_key
  source = "${path.module}/scripts/hardening.sh"
  etag   = filemd5("${path.module}/scripts/hardening.sh")

  tags = local.tags
}
