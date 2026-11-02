provider "aws" {
  region = "sa-east-1"
}

module "dlm_daily_snapshots" {
  source = "../../"

  description  = "Snapshots diarios das instancias com Backup true"
  account_name = "acme-producao"
  finops_env   = "producao"
  finops_owner = "platform-team"

  iam_role_name       = "acme-producao-dlm-lifecycle"
  target_tags         = { Backup = "true" }
  exclude_boot_volume = false

  schedules = [
    {
      name      = "daily-7d"
      copy_tags = true
      tags_to_add = {
        SnapshotCreator = "dlm"
      }
      create_rule = {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["03:00"]
      }
      retain_rule = {
        count = 7
      }
      # Cópia para a região secundária, mantida por 14 dias.
      cross_region_copy_rules = [
        {
          target    = "us-east-1"
          encrypted = true
          copy_tags = true
          retain_rule = {
            interval      = 14
            interval_unit = "DAYS"
          }
        }
      ]
    }
  ]
}

output "dlm_policy_arn" {
  value = module.dlm_daily_snapshots.policy_arn
}
