output "organization_id" {
  description = "ID da organização."
  value       = aws_organizations_organization.this.id
}

output "workloads_ou_id" {
  description = "ID da OU de workloads."
  value       = aws_organizations_organizational_unit.workloads.id
}

output "account_ids" {
  description = "IDs das contas de workload, por ambiente."
  value       = { for k, a in aws_organizations_account.workload : k => a.id }
}
