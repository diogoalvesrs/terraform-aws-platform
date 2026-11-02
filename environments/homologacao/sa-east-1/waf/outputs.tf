output "web_acl_arn" {
  description = "ARN da web ACL (usado na anotação do ingress ou na associação com o ALB)."
  value       = aws_wafv2_web_acl.this.arn
}

output "ip_blocklist_arn" {
  description = "ARN do IP set de bloqueio."
  value       = aws_wafv2_ip_set.blocklist.arn
}

output "waf_log_group_name" {
  description = "Log group que recebe os logs do WAF."
  value       = aws_cloudwatch_log_group.waf.name
}
