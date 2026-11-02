# Estado remoto em S3 na conta do ambiente. O lock usa o arquivo .tflock no
# proprio bucket (use_lockfile), sem tabela DynamoDB.
terraform {
  backend "s3" {
    bucket       = "acme-terraform-state-111111111111"
    key          = "environments/producao/global/cloudfront-s3/terraform.tfstate"
    region       = "sa-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
