output "bucket_name" {
  description = "Nome do bucket de state, para usar no backend das stacks."
  value       = aws_s3_bucket.state.id
}

output "bucket_arn" {
  description = "ARN do bucket de state."
  value       = aws_s3_bucket.state.arn
}
