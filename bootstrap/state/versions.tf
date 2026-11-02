terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Backend local de propósito: o bucket que guardaria este state ainda não
  # existe (o problema do ovo e da galinha). Esta stack roda uma vez por conta,
  # passando a conta por variável, por exemplo:
  #
  #   terraform apply -var account_id=222222222222 -var environment=homologacao
  #
  # Para cada conta use um diretório de trabalho ou workspace separado, para
  # não misturar os states locais.
  #
  # Depois do primeiro apply, o state pode ser migrado para o próprio bucket:
  # troque o bloco abaixo por um backend "s3" (bucket acme-terraform-state-<conta>,
  # use_lockfile = true) e rode terraform init -migrate-state.
  backend "local" {}
}
