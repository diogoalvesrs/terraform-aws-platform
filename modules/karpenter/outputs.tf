output "controller_iam_role_arn" {
  description = "Role IAM do controller (ligada à ServiceAccount pela Pod Identity association)."
  value       = module.karpenter.iam_role_arn
}

output "controller_iam_role_name" {
  description = "Nome da role IAM do controller."
  value       = module.karpenter.iam_role_name
}

output "node_iam_role_name" {
  description = "Nome da role dos nós lançados pelo Karpenter (usada no EC2NodeClass)."
  value       = module.karpenter.node_iam_role_name
}

output "node_iam_role_arn" {
  description = "ARN da role dos nós lançados pelo Karpenter."
  value       = module.karpenter.node_iam_role_arn
}

output "interruption_queue_name" {
  description = "Fila SQS de interrupção (settings.interruptionQueue)."
  value       = module.karpenter.queue_name
}

output "interruption_queue_arn" {
  description = "ARN da fila SQS de interrupção."
  value       = module.karpenter.queue_arn
}

output "event_rules" {
  description = "Regras do EventBridge que alimentam a fila de interrupção."
  value       = module.karpenter.event_rules
}

output "namespace" {
  description = "Namespace do controller."
  value       = var.namespace
}

output "service_account" {
  description = "ServiceAccount do controller."
  value       = var.service_account
}

output "karpenter_version" {
  description = "Versão instalada do chart e do controller."
  value       = helm_release.karpenter.version
}

output "node_class_name" {
  description = "Nome do EC2NodeClass."
  value       = var.node_class_name
}

output "node_pool_names" {
  description = "NodePools criados."
  value       = keys(var.node_pools)
}
