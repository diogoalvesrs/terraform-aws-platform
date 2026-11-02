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
