# Relação com a VPC: nenhuma. O DLM trabalha na API do EBS da conta, sem rede.
# Os volumes da instância da stack ec2 (camada app da VPC) entram pela tag.

# Snapshots diarios de EBS via Data Lifecycle Manager. Entram na politica os
# volumes de instancias com a tag Backup = "1" (ex.: a instancia da stack ec2).
module "dlm" {
  source = "../../../../modules/dlm"

  description   = "Snapshots diarios de EBS da conta acme-homologacao"
  account_name  = "acme-homologacao"
  iam_role_name = "acme-homologacao-dlm-lifecycle"

  target_tags = {
    Backup = "1"
  }

  schedules = [
    {
      name      = "daily-ebs-snapshots"
      copy_tags = true
      tags_to_add = {
        SnapshotCreator = "dlm"
      }

      create_rule = {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["05:00"]
      }

      retain_rule = {
        count = var.retain_count
      }
    }
  ]

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "backups"
  finops_workload    = "platform"
  finops_cost_center = var.finops_cost_center
}
