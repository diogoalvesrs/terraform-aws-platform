module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.repository_name
}

resource "aws_ecr_repository" "this" {
  name                 = var.repository_name
  image_tag_mutability = var.image_tag_mutability
  force_delete         = var.force_delete

  image_scanning_configuration {
    scan_on_push = var.scan_on_push
  }

  encryption_configuration {
    encryption_type = var.encryption_type
    kms_key         = var.encryption_type == "KMS" ? var.kms_key_arn : null
  }

  tags = merge(
    var.tags,
    module.finops_tags.tags,
    { Name = var.repository_name }
  )
}

resource "aws_ecr_lifecycle_policy" "this" {
  count = length(var.lifecycle_policy_rules) > 0 ? 1 : 0

  repository = aws_ecr_repository.this.name

  policy = jsonencode({
    rules = var.lifecycle_policy_rules
  })
}

# Policy de recurso opcional (ex.: perímetro de rede com aws:SourceVpce).
resource "aws_ecr_repository_policy" "this" {
  count = var.repository_policy != null ? 1 : 0

  repository = aws_ecr_repository.this.name
  policy     = var.repository_policy
}
