terraform {
  required_version = ">= 1.10" # use_lockfile no backend S3 exige 1.10+

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

locals {
  # Tags aplicadas a todos os recursos da stack via default_tags.
  default_tags = {
    Environment = var.environment
    Owner       = "platform-team"
    CostCenter  = "platform"
    ManagedBy   = "terraform"
    Repository  = "terraform-aws-platform"
    Stack       = "homologacao/global/cloudfront-s3"
  }
}

# Regiao principal: bucket de origem e distribuicao.
provider "aws" {
  region = var.aws_region

  assume_role {
    role_arn     = var.terraform_role_arn
    session_name = "terraform-homologacao-cloudfront-s3"
  }

  default_tags {
    tags = local.default_tags
  }
}

# O CloudFront so aceita certificados ACM emitidos em us-east-1.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  assume_role {
    role_arn     = var.terraform_role_arn
    session_name = "terraform-homologacao-cloudfront-s3"
  }

  default_tags {
    tags = local.default_tags
  }
}
