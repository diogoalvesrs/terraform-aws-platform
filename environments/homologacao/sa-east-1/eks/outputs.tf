output "cluster_name" {
  description = "Nome do cluster."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Endpoint da API do cluster."
  value       = module.eks.cluster_endpoint
}

output "oidc_provider_arn" {
  description = "OIDC provider usado pelas roles IRSA."
  value       = module.eks.oidc_provider_arn
}

output "node_security_group_id" {
  description = "Security group compartilhado dos nos."
  value       = module.eks.node_security_group_id
}

output "orders_api_irsa_role_arn" {
  description = "Role IRSA do orders-api (anotar na ServiceAccount)."
  value       = module.orders_api_irsa.iam_role_arn
}

output "configure_kubectl" {
  description = "Comando para atualizar o kubeconfig."
  value       = "aws eks --region ${var.aws_region} update-kubeconfig --name ${module.eks.cluster_name}"
}

output "cluster_arn" {
  description = "ARN do cluster."
  value       = module.eks.cluster_arn
}

output "cluster_version" {
  description = "Versão do Kubernetes do cluster (conferir a matriz de compatibilidade do Karpenter)."
  value       = module.eks.cluster_version
}

output "cluster_certificate_authority_data" {
  description = "CA do cluster em base64, para os providers helm e kubernetes das outras stacks."
  value       = module.eks.cluster_certificate_authority_data
}

output "cluster_security_group_id" {
  description = "Security group do control plane criado pelo módulo."
  value       = module.eks.cluster_security_group_id
}

output "system_node_group_iam_role_arn" {
  description = "Role IAM dos nós do node group system."
  value       = module.eks.eks_managed_node_groups["system"].iam_role_arn
}
