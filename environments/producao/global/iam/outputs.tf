output "orders_api_role_arn" {
  description = "ARN da role da aplicação orders-api."
  value       = aws_iam_role.orders_api.arn
}

output "orders_api_instance_profile_name" {
  description = "Nome do instance profile para usar nas instâncias EC2."
  value       = aws_iam_instance_profile.orders_api.name
}

output "github_oidc_provider_arn" {
  description = "ARN do OIDC provider do GitHub Actions."
  value       = aws_iam_openid_connect_provider.github.arn
}

output "github_deploy_role_arn" {
  description = "ARN da role de deploy (valor de role-to-assume no aws-actions/configure-aws-credentials)."
  value       = aws_iam_role.github_deploy.arn
}
