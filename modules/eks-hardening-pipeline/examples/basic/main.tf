provider "aws" {
  region = "sa-east-1"
}

module "eks_hardening_pipeline" {
  source = "../../"

  region           = "sa-east-1"
  eks_cluster_name = "acme-producao-eks"
  versions_ahead   = 2
  ami_architecture = "x86_64"

  # Instância de build na subnet privada e com o SG dos nodes do cluster.
  build_subnet_id          = "subnet-0a1b2c3d4e5f67890"
  build_security_group_ids = ["sg-0a1b2c3d4e5f67890"]

  artifacts_bucket_name = "acme-producao-eks-hardening-artifacts"
  kms_key_arn           = "arn:aws:kms:sa-east-1:111111111111:key/11111111-2222-3333-4444-555555555555"

  trusted_cidrs               = ["10.10.0.0/16"]
  cloudwatch_log_group_prefix = "acme-producao-eks-nodes"

  root_volume_size_gib  = 80
  keep_last_per_version = 2

  finops_env   = "producao"
  finops_owner = "platform-team"
}

output "orchestrator_lambda" {
  value = module.eks_hardening_pipeline.lambda_function_name
}

output "slack_webhook_secret_arn" {
  value = module.eks_hardening_pipeline.slack_webhook_secret_arn
}
