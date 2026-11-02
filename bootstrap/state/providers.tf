provider "aws" {
  region = var.region

  # Usa a mesma role de execução das demais stacks, na conta alvo.
  assume_role {
    role_arn     = "arn:aws:iam::${var.account_id}:role/acme-terraform-execution"
    session_name = "terraform-bootstrap-state"
  }

  # Garante que o apply nunca aconteça em uma conta diferente da informada.
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      ManagedBy   = "terraform"
      Stack       = "bootstrap-state"
      Environment = var.environment
    }
  }
}
