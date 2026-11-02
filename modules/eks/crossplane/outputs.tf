output "role_arn" {
  description = "ARN da role do controller Crossplane."
  value       = aws_iam_role.crossplane.arn
}

output "role_name" {
  description = "Nome da role do controller Crossplane."
  value       = aws_iam_role.crossplane.name
}

output "boundary_arn" {
  description = "ARN da permissions boundary. Anexar a TODA role que o Crossplane pode modificar (PutRolePolicy/AttachRolePolicy) para limitar escalada de privilégio."
  value       = aws_iam_policy.crossplane_boundary.arn
}

output "managed_by_tag" {
  description = "Valor da tag ManagedBy que identifica os recursos que o Crossplane pode modificar."
  value       = local.managed_by_tag
}

output "pod_identity_association_id" {
  description = "ID da associação de Pod Identity do provider AWS."
  value       = aws_eks_pod_identity_association.crossplane.association_id
}
