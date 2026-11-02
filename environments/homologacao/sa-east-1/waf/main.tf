# Relação com a VPC: a VPC não tem ALB público. A API Gateway é REGIONAL, mas a
# resource policy dela só aceita chamadas vindas do IP do NAT do ambiente, então
# não há tráfego aberto da internet para filtrar e a web ACL não é associada a
# ela (seria custo mensal sem ganho). A web ACL fica pronta para um ALB futuro
# (variável load_balancer_arn).
# FinOps: a web ACL e as regras gerenciadas cobram por mês mesmo sem associação.
# Por isso todos os recursos dependem de load_balancer_arn: vazio (hoje, sem
# ALB) não cria nada e não cobra; informar o ARN cria a web ACL, os logs e a
# associação de uma vez.

locals {
  name    = "acme-${var.environment}"
  enabled = var.load_balancer_arn != ""
}

################################################################################
# IP set (lista de bloqueio)
################################################################################

resource "aws_wafv2_ip_set" "blocklist" {
  count = local.enabled ? 1 : 0

  name               = "${local.name}-ip-blocklist"
  description        = "Enderecos bloqueados, atacantes identificados"
  scope              = "REGIONAL"
  ip_address_version = "IPV4"
  addresses          = var.blocked_ip_addresses
}

################################################################################
# Web ACL
################################################################################

resource "aws_wafv2_web_acl" "this" {
  count = local.enabled ? 1 : 0

  name        = "${local.name}-web-acl"
  description = "Web ACL regional dos load balancers de ${var.environment}"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  # Regra 0: lista de bloqueio própria
  rule {
    name     = "ip-blocklist"
    priority = 0

    action {
      dynamic "count" {
        for_each = var.blocklist_action == "count" ? [1] : []
        content {}
      }
      dynamic "block" {
        for_each = var.blocklist_action == "block" ? [1] : []
        content {}
      }
    }

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.blocklist[0].arn
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${local.name}-ip-blocklist"
      sampled_requests_enabled   = true
    }
  }

  # Regra 1: reputação de IP da AWS. As sub-regras começam em count para
  # observar falsos positivos antes de bloquear.
  rule {
    name     = "AWS-AWSManagedRulesAmazonIpReputationList"
    priority = 1

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesAmazonIpReputationList"

        rule_action_override {
          name = "AWSManagedReconnaissanceList"
          action_to_use {
            count {}
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesAmazonIpReputationList"
      sampled_requests_enabled   = true
    }
  }

  # Regra 2: conjunto básico (OWASP comum)
  rule {
    name     = "AWS-AWSManagedRulesCommonRuleSet"
    priority = 2

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"

        # Uploads grandes da API seriam barrados pelo limite de corpo.
        rule_action_override {
          name = "SizeRestrictions_BODY"
          action_to_use {
            count {}
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesCommonRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # Regra 3: injeção de SQL
  rule {
    name     = "AWS-AWSManagedRulesSQLiRuleSet"
    priority = 3

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesSQLiRuleSet"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWS-AWSManagedRulesSQLiRuleSet"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.name}-web-acl"
    sampled_requests_enabled   = true
  }
}

################################################################################
# Logs do WAF (o nome do log group precisa começar com aws-waf-logs-)
################################################################################

resource "aws_cloudwatch_log_group" "waf" {
  count = local.enabled ? 1 : 0

  name              = "aws-waf-logs-${local.name}"
  retention_in_days = var.log_retention_days
}

resource "aws_wafv2_web_acl_logging_configuration" "this" {
  count = local.enabled ? 1 : 0

  resource_arn            = aws_wafv2_web_acl.this[0].arn
  log_destination_configs = [aws_cloudwatch_log_group.waf[0].arn]

  # Não grava cabeçalhos sensíveis no log.
  redacted_fields {
    single_header {
      name = "authorization"
    }
  }

  redacted_fields {
    single_header {
      name = "cookie"
    }
  }
}

################################################################################
# Associação com o load balancer
################################################################################

resource "aws_wafv2_web_acl_association" "alb" {
  count = local.enabled ? 1 : 0

  resource_arn = var.load_balancer_arn
  web_acl_arn  = aws_wafv2_web_acl.this[0].arn
}
