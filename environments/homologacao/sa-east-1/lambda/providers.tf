terraform {
  required_version = ">= 1.10" # use_lockfile no backend S3 exige 1.10+

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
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
    Stack       = "homologacao/sa-east-1/lambda"
  }
}

provider "aws" {
  region = var.aws_region

  assume_role {
    role_arn     = var.terraform_role_arn
    session_name = "terraform-homologacao-lambda"
  }

  default_tags {
    tags = local.default_tags
  }
}
