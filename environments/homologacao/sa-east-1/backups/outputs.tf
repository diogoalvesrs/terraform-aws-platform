output "dlm_policy_arn" {
  description = "ARN da politica do DLM."
  value       = module.dlm.policy_arn
}

output "dlm_role_arn" {
  description = "Role usada pelo DLM."
  value       = module.dlm.iam_role_arn
}
