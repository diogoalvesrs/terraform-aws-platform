variable "workload_accounts" {
  description = "Contas de workload da organização. O e-mail precisa ser único por conta (subaddressing com +)."
  type = map(object({
    name  = string
    email = string
  }))
  default = {
    producao = {
      name  = "acme-producao"
      email = "platform-team+producao@example.com"
    }
    homologacao = {
      name  = "acme-homologacao"
      email = "platform-team+homologacao@example.com"
    }
  }
}

variable "allowed_regions" {
  description = "Regiões liberadas pela SCP. us-east-1 fica por causa de serviços globais (IAM, ACM do CloudFront)."
  type        = list(string)
  default     = ["sa-east-1", "us-east-1"]
}
