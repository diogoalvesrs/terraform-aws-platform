terraform {
  required_version = ">= 1.10" # use_lockfile no backend S3 exige 1.10+

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

# O Terraform roda com credenciais da conta de automação e assume a role de
# execução na conta alvo. Nenhuma credencial fica no código.
provider "aws" {
  region = "us-east-1"

  assume_role {
    role_arn     = "arn:aws:iam::111111111111:role/acme-terraform-execution"
    session_name = "terraform-producao"
  }

  # Mesmo conjunto de tags do módulo finops-tags, aplicado a todos os recursos.
  default_tags {
    tags = {
      Environment = "producao"
      Owner       = "platform-team"
      CostCenter  = "platform"
      ManagedBy   = "terraform"
      Repository  = "terraform-aws-platform"
    }
  }
}
