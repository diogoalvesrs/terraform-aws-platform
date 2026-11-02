provider "aws" {
  region = "sa-east-1"
}

module "payments_worker_irsa" {
  source = "../../"

  name                 = "payments-worker"
  environment          = "producao"
  eks_cluster_name     = "acme-producao-eks"
  namespace            = "payments-worker"
  service_account_name = "payments-worker"

  # Menor privilégio: só consome a fila do próprio serviço
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:ChangeMessageVisibility",
          "sqs:GetQueueAttributes",
          "sqs:GetQueueUrl",
        ]
        Resource = "arn:aws:sqs:sa-east-1:111111111111:acme-producao-payments-worker"
      }
    ]
  })

  finops_owner   = "payments-team"
  finops_service = "payments-worker"
}

# Use este valor na annotation eks.amazonaws.com/role-arn da ServiceAccount
output "service_account_annotations" {
  value = module.payments_worker_irsa.service_account_annotations
}
