# Estado remoto em S3 com lock nativo (use_lockfile), sem tabela DynamoDB.
terraform {
  backend "s3" {
    bucket       = "acme-terraform-state-111111111111"
    key          = "environments/producao/sa-east-1/monitoring/terraform.tfstate"
    region       = "sa-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
