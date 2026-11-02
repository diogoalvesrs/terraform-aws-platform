data "aws_caller_identity" "current" {}

locals {
  fifo_str   = var.fifo ? ".fifo" : "" # Tópicos FIFO exigem o sufixo .fifo no nome
  account_id = data.aws_caller_identity.current.account_id

  topic_name = "${var.topic_name}${local.fifo_str}"

  # Statement extra que permite às roles informadas publicar no tópico.
  # Fica vazio quando não há publishers explícitos, mantendo só a policy padrão.
  publisher_statements = length(var.publisher_role_arns) > 0 ? [
    {
      Sid       = "AllowPublisherRoles"
      Effect    = "Allow"
      Principal = { AWS = var.publisher_role_arns }
      Action    = "SNS:Publish"
      Resource  = aws_sns_topic.topic.arn
    }
  ] : []

  # Nega qualquer chamada ao tópico sem TLS (aws:SecureTransport = false).
  deny_insecure_transport = [
    {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "SNS:*"
      Resource  = aws_sns_topic.topic.arn
      Condition = {
        Bool = { "aws:SecureTransport" = "false" }
      }
    }
  ]

  # Statements extras da stack, com o Resource do tópico preenchido aqui.
  extra_statements = [for s in var.additional_policy_statements : merge(s, { Resource = aws_sns_topic.topic.arn })]
}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner != null ? var.finops_owner : ""
  finops_env         = var.finops_env != null ? var.finops_env : ""
  raw_environment    = var.app_local
  finops_service     = var.finops_service != null ? var.finops_service : ""
  finops_workload    = var.finops_workload != null ? var.finops_workload : ""
  finops_cost_center = var.finops_cost_center != null ? var.finops_cost_center : ""
  identifier         = var.app_name
}

resource "aws_sns_topic" "topic" {
  name                        = local.topic_name
  fifo_topic                  = var.fifo
  content_based_deduplication = var.fifo ? var.content_based_deduplication : false
  kms_master_key_id           = var.kms_master_key_id

  tags = merge(
    { Name = var.app_name },
    module.finops_tags.tags,
    var.tags
  )
}

# Policy padrão restrita à própria conta (AWS:SourceOwner), Deny sem TLS e
# publishers opcionais
resource "aws_sns_topic_policy" "topic" {
  arn = aws_sns_topic.topic.arn

  policy = jsonencode({
    Version = "2008-10-17"
    Id      = "__default_policy_ID"
    Statement = concat([
      {
        Sid       = "__default_statement_ID"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action = [
          "SNS:GetTopicAttributes",
          "SNS:SetTopicAttributes",
          "SNS:AddPermission",
          "SNS:RemovePermission",
          "SNS:DeleteTopic",
          "SNS:Subscribe",
          "SNS:ListSubscriptionsByTopic",
          "SNS:Publish",
        ]
        Resource = aws_sns_topic.topic.arn
        Condition = {
          StringEquals = { "AWS:SourceOwner" = local.account_id }
        }
      }
    ], local.deny_insecure_transport, local.publisher_statements, local.extra_statements)
  })
}
