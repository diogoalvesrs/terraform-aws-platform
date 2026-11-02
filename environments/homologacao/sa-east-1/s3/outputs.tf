output "bucket_id" {
  description = "Nome do bucket."
  value       = module.orders_api_documents.bucket_id
}

output "bucket_arn" {
  description = "ARN do bucket."
  value       = module.orders_api_documents.bucket_arn
}
