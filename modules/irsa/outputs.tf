output "iam_role_arn" {
  description = "ARN da role da ServiceAccount."
  value       = aws_iam_role.this.arn
}

output "iam_role_name" {
  description = "Nome da role."
  value       = aws_iam_role.this.name
}

output "iam_policy_arn" {
  description = "ARN da policy customizada (null se não criada)."
  value       = var.policy_json != null ? aws_iam_policy.this[0].arn : null
}

output "iam_policy_name" {
  description = "Nome da policy customizada (null se não criada)."
  value       = var.policy_json != null ? aws_iam_policy.this[0].name : null
}

output "aws_account_id" {
  description = "ID da conta usado na trust policy (detectado ou informado)."
  value       = local.aws_account_id
}

output "oidc_issuer_url" {
  description = "URL do OIDC issuer do cluster EKS."
  value       = local.oidc_issuer_url
}

output "service_account_annotations" {
  description = "Annotations a adicionar na ServiceAccount do Kubernetes."
  value = {
    "eks.amazonaws.com/role-arn" = aws_iam_role.this.arn
  }
}
