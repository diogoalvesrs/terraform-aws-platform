# Restrições de versão do exemplo, alinhadas ao versions.tf do módulo.
# O provider random é usado pelo próprio exemplo para gerar o token de autenticação.
terraform {
  required_version = ">= 1.6"
  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}
