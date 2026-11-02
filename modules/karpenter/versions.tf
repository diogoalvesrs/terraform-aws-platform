terraform {
  required_version = ">= 1.6"

  # Os providers aws e helm vêm do chamador: o módulo não declara bloco provider.
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }
}
