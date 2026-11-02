output "web_acl_arn" {
  description = "ARN da web ACL, usado na anotação do ingress ou na associação com o ALB (null sem load_balancer_arn)."
  value       = try(aws_wafv2_web_acl.this[0].arn, null)
}

output "ip_blocklist_arn" {
  description = "ARN do IP set de bloqueio (null sem load_balancer_arn)."
  value       = try(aws_wafv2_ip_set.blocklist[0].arn, null)
}

output "waf_log_group_name" {
  description = "Log group que recebe os logs do WAF (null sem load_balancer_arn)."
  value       = try(aws_cloudwatch_log_group.waf[0].name, null)
}
