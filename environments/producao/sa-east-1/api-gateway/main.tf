# API REST do servico notifications com integracao proxy na Lambda da stack
# lambda. Rotas marcadas como private exigem autorizacao AWS_IAM: o cliente
# assina a requisicao com SigV4 e precisa de execute-api:Invoke na policy da
# sua role. Aplique a stack lambda antes desta.
#
# Endpoint REGIONAL, sem VPC endpoint de interface (FinOps). A resource policy
# só aceita chamadas vindas do IP fixo do NAT único do ambiente (aws:SourceIp =
# output nat_public_ip da stack network): os clientes da VPC saem pelo NAT e
# usam a URL padrão https://<api-id>.execute-api.<regiao>.amazonaws.com.
# Qualquer outra origem na internet é negada antes de chegar na Lambda.
data "terraform_remote_state" "lambda" {
  backend = "s3"

  config = {
    bucket = "acme-terraform-state-111111111111"
    key    = "environments/producao/sa-east-1/lambda/terraform.tfstate"
    region = "sa-east-1"
  }
}

locals {
  # IP público fixo de saída do ambiente (NAT Gateway único da stack network).
  nat_source_cidr = "${data.terraform_remote_state.network.outputs.nat_public_ip}/32"
}

# Resource policy: libera a invocação e nega o que não vier do IP do NAT.
data "aws_iam_policy_document" "api_policy" {
  statement {
    sid     = "PermitirInvocacao"
    effect  = "Allow"
    actions = ["execute-api:Invoke"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = ["execute-api:/*"]
  }

  statement {
    sid     = "NegarForaDoNat"
    effect  = "Deny"
    actions = ["execute-api:Invoke"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = ["execute-api:/*"]

    condition {
      test     = "NotIpAddress"
      variable = "aws:SourceIp"
      values   = [local.nat_source_cidr]
    }
  }
}

module "notifications_api" {
  source = "../../../../modules/api-gateway"

  app_name    = "notifications-api"
  environment = var.environment

  lambda_arn_integration = data.terraform_remote_state.lambda.outputs.function_arn
  function_name          = data.terraform_remote_state.lambda.outputs.function_name

  api_endpoints = {
    "/v1/health" = {
      "GET" = { private = false }
    }
    "/v1/notifications" = {
      "GET"  = { private = true }
      "POST" = { private = true }
    }
  }

  endpoint_type   = "REGIONAL"
  resource_policy = data.aws_iam_policy_document.api_policy.json

  # Throttling em todos os metodos do stage, metricas detalhadas, access log
  # (retencao de 90 dias) e alarmes de 5XX e latencia p99 no topico de alertas.
  throttle_settings = {
    burst_limit = 100
    rate_limit  = 50
  }
  access_log_retention_days = 90
  alarm_sns_topic_arn       = data.terraform_remote_state.monitoring.outputs.alerts_topic_arn
  alarm_5xx_threshold       = 5
  alarm_latency_p99_ms      = 2000

  # Sem domínio customizado: os clientes usam a URL padrão execute-api.

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  finops_service     = "notifications"
  finops_workload    = "notifications"
  finops_cost_center = var.finops_cost_center

  # O access log do stage exige a role de CloudWatch ja registrada na conta.
  depends_on = [aws_api_gateway_account.this]
}

# O modulo nomeia a API como "<environment>-<app_name>"; a busca abaixo expoe
# o ID e a URL de invocacao nos outputs da stack.
data "aws_api_gateway_rest_api" "this" {
  name = "${var.environment}-notifications-api"

  depends_on = [module.notifications_api]
}

################################################################################
# Role de CloudWatch Logs do API Gateway (configuracao da conta na regiao)
################################################################################

# O access log do stage so funciona com uma role de CloudWatch Logs registrada
# nas settings do API Gateway desta conta e regiao. A configuracao e unica por
# conta/regiao: se outra stack passar a gerencia-la, remova daqui.
data "aws_iam_policy_document" "apigateway_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["apigateway.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = ["111111111111"]
    }
  }
}

resource "aws_iam_role" "apigateway_cloudwatch" {
  name               = "acme-producao-apigateway-cloudwatch"
  description        = "Permite ao API Gateway gravar access logs no CloudWatch Logs"
  assume_role_policy = data.aws_iam_policy_document.apigateway_assume.json
}

resource "aws_iam_role_policy_attachment" "apigateway_cloudwatch" {
  role       = aws_iam_role.apigateway_cloudwatch.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
}

resource "aws_api_gateway_account" "this" {
  cloudwatch_role_arn = aws_iam_role.apigateway_cloudwatch.arn

  depends_on = [aws_iam_role_policy_attachment.apigateway_cloudwatch]
}
