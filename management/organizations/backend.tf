# Estado remoto em S3 com lock nativo (use_lockfile), sem tabela DynamoDB.
terraform {
  backend "s3" {
    bucket       = "acme-terraform-state-000000000000"
    key          = "management/organizations/terraform.tfstate"
    region       = "sa-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
