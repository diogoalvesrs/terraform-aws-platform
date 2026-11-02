output "karpenter_version" {
  description = "Versao instalada do Karpenter."
  value       = module.karpenter.karpenter_version
}

output "controller_iam_role_arn" {
  description = "Role IAM do controller (Pod Identity)."
  value       = module.karpenter.controller_iam_role_arn
}

output "node_iam_role_name" {
  description = "Role dos nos lancados pelo Karpenter."
  value       = module.karpenter.node_iam_role_name
}

output "node_iam_role_arn" {
  description = "ARN da role dos nos lancados pelo Karpenter."
  value       = module.karpenter.node_iam_role_arn
}

output "interruption_queue_name" {
  description = "Fila SQS de interrupcao."
  value       = module.karpenter.interruption_queue_name
}

output "node_pool_names" {
  description = "NodePools criados."
  value       = module.karpenter.node_pool_names
}
