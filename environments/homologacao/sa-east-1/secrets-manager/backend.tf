# Estado remoto em S3 na conta do ambiente. O lock usa o arquivo .tflock no
# proprio bucket (use_lockfile), sem tabela DynamoDB.
terraform {
  backend "s3" {
    bucket       = "acme-terraform-state-222222222222"
    key          = "environments/homologacao/sa-east-1/secrets-manager/terraform.tfstate"
    region       = "sa-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
