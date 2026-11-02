# Topico de eventos de pedidos (fan-out). O orders-api publica e os
# consumidores assinam com filas SQS; a fila do payments-worker (stack sqs)
# e um exemplo. Os alertas de infraestrutura usam o topico da stack monitoring.

data "aws_caller_identity" "current" {}

# Perímetro de rede do tópico. Não há endpoint de interface de SNS na VPC (custo
# por hora e por zona): o tráfego da camada app sai pelo NAT Gateway da VPC,
# por isso a condição usa aws:SourceVpc e não aws:SourceVpce.
# A AWS só preenche aws:SourceVpc quando a chamada passa por um VPC endpoint;
# negar quando a chave falta bloquearia a própria camada app. Então:
#   * DenyOtherVpcs: nega chamadas que chegam por endpoint de outra VPC
#     (chave presente e diferente). Se a rede compartilhada centralizar um
#     endpoint de SNS, inclua a VPC dela em allowed_source_vpc_ids.
#   * DenyOutsideAccount: nega principals de fora da conta, inclusive serviços
#     da AWS. O tópico usa a chave gerenciada alias/aws/sns, que EventBridge e
#     CloudWatch não conseguem usar; por isso eles não publicam aqui (alertas
#     vão para o tópico da stack monitoring, que tem CMK própria).
# A role do Terraform é da própria conta e fica de fora dos dois.
locals {
  allowed_source_vpc_ids = [data.terraform_remote_state.network.outputs.vpc_id]

  network_perimeter_statements = [
    {
      Sid       = "DenyOtherVpcs"
      Effect    = "Deny"
      Principal = "*"
      Action    = "SNS:*"
      Condition = {
        Null            = { "aws:SourceVpc" = "false" }
        StringNotEquals = { "aws:SourceVpc" = local.allowed_source_vpc_ids }
        ArnNotEquals    = { "aws:PrincipalArn" = var.terraform_role_arn }
      }
    },
    {
      Sid       = "DenyOutsideAccount"
      Effect    = "Deny"
      Principal = "*"
      Action    = "SNS:*"
      Condition = {
        StringNotEquals = { "aws:PrincipalAccount" = data.aws_caller_identity.current.account_id }
      }
    },
  ]
}

module "orders_events" {
  source = "../../../../modules/sns"

  topic_name = "acme-homologacao-orders-events"
  app_name   = "orders-events"
  app_local  = var.environment

  # Standard: entrega at-least-once, sem ordenacao garantida.
  fifo = false

  # SSE com a chave gerenciada da AWS (padrao do modulo). So publicadores IAM
  # da conta (orders-api) usam esta chave; nenhum servico AWS publica aqui.
  kms_master_key_id = "alias/aws/sns"

  additional_policy_statements = local.network_perimeter_statements

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "orders-api"
  finops_workload    = "orders"
  finops_cost_center = var.finops_cost_center
}
