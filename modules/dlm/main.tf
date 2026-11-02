data "aws_region" "current" {}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.account_name
}

locals {
  execution_role_arn = var.execution_role_arn != null ? var.execution_role_arn : aws_iam_role.dlm[0].arn

  common_tags = merge(var.tags, module.finops_tags.tags, {
    Name = "dlm-${var.account_name}-${data.aws_region.current.name}"
  })

  # Alguma schedule usa scripts pré/pós snapshot? (anexa a policy de SSM)
  any_scripts = anytrue([
    for s in var.schedules : length(s.create_rule.scripts) > 0
  ])

  # Alguma schedule copia snapshots para outra região? (libera ec2:CopySnapshot)
  any_cross_region_copy = anytrue([
    for s in var.schedules : length(s.cross_region_copy_rules) > 0
  ])

  # Alguma cópia entre regiões usa CMK? (libera permissões de KMS)
  any_cross_region_kms = anytrue(flatten([
    for s in var.schedules : [
      for r in s.cross_region_copy_rules : r.cmk_arn != null
    ]
  ]))
}

# ---------------------------------------------------------------------------
# Role IAM do DLM (criada só quando execution_role_arn não é informado)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "dlm_assume_role" {
  statement {
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["dlm.amazonaws.com"]
    }
    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "dlm" {
  count = var.execution_role_arn == null ? 1 : 0

  name               = var.iam_role_name
  description        = "IAM Role used by AWS Data Lifecycle Manager"
  assume_role_policy = data.aws_iam_policy_document.dlm_assume_role.json
  tags               = local.common_tags
}

data "aws_iam_policy_document" "dlm_lifecycle" {
  statement {
    effect = "Allow"
    actions = [
      "ec2:CreateSnapshot",
      "ec2:CreateSnapshots",
      "ec2:DescribeInstances",
      "ec2:DescribeVolumes",
      "ec2:DescribeSnapshots",
    ]
    resources = ["*"]
  }

  # Só apaga snapshots criados pelo DLM. A tag aws:dlm:lifecycle-policy-id é
  # aplicada pelo próprio serviço e o prefixo aws: não pode ser gravado por
  # usuários, então snapshots manuais ou de outras ferramentas ficam de fora.
  statement {
    effect    = "Allow"
    actions   = ["ec2:DeleteSnapshot"]
    resources = ["arn:aws:ec2:*::snapshot/*"]

    condition {
      test     = "Null"
      variable = "aws:ResourceTag/aws:dlm:lifecycle-policy-id"
      values   = ["false"]
    }
  }

  statement {
    effect    = "Allow"
    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:*::snapshot/*"]
  }

  dynamic "statement" {
    for_each = local.any_cross_region_copy ? [1] : []
    content {
      effect    = "Allow"
      actions   = ["ec2:CopySnapshot"]
      resources = ["*"]
    }
  }

  dynamic "statement" {
    for_each = local.any_cross_region_kms ? [1] : []
    content {
      effect = "Allow"
      actions = [
        "kms:CreateGrant",
        "kms:Decrypt",
        "kms:DescribeKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:ReEncryptFrom",
        "kms:ReEncryptTo",
      ]
      resources = ["*"]
    }
  }
}

resource "aws_iam_role_policy" "dlm_lifecycle" {
  count = var.execution_role_arn == null ? 1 : 0

  name   = "${var.iam_role_name}-policy"
  role   = aws_iam_role.dlm[0].id
  policy = data.aws_iam_policy_document.dlm_lifecycle.json
}

# Policy gerenciada de SSM, necessária quando a schedule executa scripts.
data "aws_iam_policy" "dlm_ssm" {
  count = (var.execution_role_arn == null && local.any_scripts) ? 1 : 0
  name  = "AWSDataLifecycleManagerSSMFullAccess"
}

resource "aws_iam_role_policy_attachment" "dlm_ssm" {
  count = (var.execution_role_arn == null && local.any_scripts) ? 1 : 0

  role       = aws_iam_role.dlm[0].id
  policy_arn = data.aws_iam_policy.dlm_ssm[0].arn
}

# ---------------------------------------------------------------------------
# Política de ciclo de vida de snapshots EBS
# ---------------------------------------------------------------------------
resource "aws_dlm_lifecycle_policy" "this" {
  description        = var.description
  execution_role_arn = local.execution_role_arn
  state              = var.state
  tags               = local.common_tags

  policy_details {
    resource_types     = ["INSTANCE"]
    resource_locations = var.resource_locations
    policy_type        = "EBS_SNAPSHOT_MANAGEMENT"
    target_tags        = var.target_tags

    dynamic "parameters" {
      for_each = var.exclude_boot_volume != null ? [1] : []
      content {
        exclude_boot_volume = var.exclude_boot_volume
      }
    }

    dynamic "schedule" {
      for_each = var.schedules
      content {
        name        = schedule.value.name
        copy_tags   = schedule.value.copy_tags
        tags_to_add = schedule.value.tags_to_add

        create_rule {
          interval        = schedule.value.create_rule.interval
          interval_unit   = schedule.value.create_rule.interval != null ? schedule.value.create_rule.interval_unit : null
          times           = schedule.value.create_rule.times
          cron_expression = schedule.value.create_rule.cron_expression
          location        = schedule.value.create_rule.location

          dynamic "scripts" {
            for_each = schedule.value.create_rule.scripts
            content {
              execute_operation_on_script_failure = scripts.value.execute_operation_on_script_failure
              execution_handler                   = scripts.value.execution_handler
              execution_handler_service           = scripts.value.execution_handler_service
              execution_timeout                   = scripts.value.execution_timeout
              maximum_retry_count                 = scripts.value.maximum_retry_count
              stages                              = scripts.value.stages
            }
          }
        }

        retain_rule {
          count         = schedule.value.retain_rule.count
          interval      = schedule.value.retain_rule.interval
          interval_unit = schedule.value.retain_rule.interval_unit
        }

        dynamic "fast_restore_rule" {
          for_each = schedule.value.fast_restore_rule != null ? [schedule.value.fast_restore_rule] : []
          content {
            availability_zones = fast_restore_rule.value.availability_zones
            count              = fast_restore_rule.value.count
            interval           = fast_restore_rule.value.interval
            interval_unit      = fast_restore_rule.value.interval_unit
          }
        }

        dynamic "cross_region_copy_rule" {
          for_each = schedule.value.cross_region_copy_rules
          content {
            target    = cross_region_copy_rule.value.target
            encrypted = cross_region_copy_rule.value.encrypted
            cmk_arn   = cross_region_copy_rule.value.cmk_arn
            copy_tags = cross_region_copy_rule.value.copy_tags

            retain_rule {
              interval      = cross_region_copy_rule.value.retain_rule.interval
              interval_unit = cross_region_copy_rule.value.retain_rule.interval_unit
            }

            dynamic "deprecate_rule" {
              for_each = cross_region_copy_rule.value.deprecate_rule != null ? [cross_region_copy_rule.value.deprecate_rule] : []
              content {
                interval      = deprecate_rule.value.interval
                interval_unit = deprecate_rule.value.interval_unit
              }
            }
          }
        }

        dynamic "share_rule" {
          for_each = schedule.value.share_rule != null ? [schedule.value.share_rule] : []
          content {
            target_accounts       = share_rule.value.target_accounts
            unshare_interval      = share_rule.value.unshare_interval
            unshare_interval_unit = share_rule.value.unshare_interval_unit
          }
        }

        dynamic "archive_rule" {
          for_each = schedule.value.archive_rule != null ? [schedule.value.archive_rule] : []
          content {
            archive_retain_rule {
              retention_archive_tier {
                count         = archive_rule.value.retention_archive_tier.count
                interval      = archive_rule.value.retention_archive_tier.interval
                interval_unit = archive_rule.value.retention_archive_tier.interval_unit
              }
            }
          }
        }

        dynamic "deprecate_rule" {
          for_each = schedule.value.deprecate_rule != null ? [schedule.value.deprecate_rule] : []
          content {
            count         = deprecate_rule.value.count
            interval      = deprecate_rule.value.interval
            interval_unit = deprecate_rule.value.interval_unit
          }
        }
      }
    }
  }
}
