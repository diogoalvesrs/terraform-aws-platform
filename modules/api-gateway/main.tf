data "aws_region" "current" {}

module "finops_tags" {
  source = "../finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = var.finops_service
  finops_workload    = var.finops_workload
  finops_cost_center = var.finops_cost_center
  identifier         = var.app_name
}

locals {
  tags = merge(module.finops_tags.tags, var.tags, {
    Name = var.app_name
  })

  create_custom_domain = var.domain_name != ""

  create_alarms = var.alarm_sns_topic_arn != ""
  alarm_actions = [var.alarm_sns_topic_arn]

  # URI de integração proxy com a Lambda, usando a região do provider.
  lambda_integration_uri = "arn:aws:apigateway:${data.aws_region.current.name}:lambda:path/2015-03-31/functions/${var.lambda_arn_integration}/invocations"

  # Resposta mock do método OPTIONS, adicionada em todo path para habilitar CORS.
  cors_options = {
    responses = {
      "200" = {
        description = "CORS successful response"
        headers = {
          "Access-Control-Allow-Origin"  = { schema = { type = "string" } }
          "Access-Control-Allow-Methods" = { schema = { type = "string" } }
          "Access-Control-Allow-Headers" = { schema = { type = "string" } }
        }
      }
    }
    x-amazon-apigateway-integration = {
      type = "mock"
      requestTemplates = {
        "application/json" = "{\"statusCode\": 200}"
      }
      responses = {
        "default" = {
          statusCode = "200"
          responseParameters = {
            "method.response.header.Access-Control-Allow-Methods" = "'${var.cors_allow_methods}'"
            "method.response.header.Access-Control-Allow-Headers" = "'${var.cors_allow_headers}'"
            "method.response.header.Access-Control-Allow-Origin"  = "'${var.cors_allow_origin}'"
          }
          responseTemplates = {
            "application/json" = ""
          }
        }
      }
    }
  }
}

# ---------------------------------------------------------------------------
# API REST definida por OpenAPI: cada path/método de var.api_endpoints vira uma
# integração aws_proxy com a mesma Lambda. private = true exige autorização
# AWS_IAM: a chamada precisa ser assinada com SigV4 por um principal IAM com
# execute-api:Invoke (API key não é controle de acesso, só identifica cliente).
# ---------------------------------------------------------------------------
resource "aws_api_gateway_rest_api" "this" {
  name                         = "${var.environment}-${var.app_name}"
  description                  = var.description
  disable_execute_api_endpoint = var.disable_execute_api_endpoint
  put_rest_api_mode            = "overwrite"
  policy                       = var.resource_policy

  body = jsonencode({
    openapi = "3.0.1"
    info = {
      title   = "${var.environment}-${var.app_name}"
      version = "1.0"
    }
    paths = {
      for path, methods in var.api_endpoints : path => merge({
        for method, options in methods : lower(method) => {
          security = try(options.private, false) ? [{ sigv4 = [] }] : []

          x-amazon-apigateway-integration = {
            httpMethod = "POST"
            type       = "aws_proxy"
            uri        = local.lambda_integration_uri
          }
        }
      }, { options = local.cors_options })
    }
    components = {
      securitySchemes = {
        sigv4 = {
          type                         = "apiKey"
          name                         = "Authorization"
          in                           = "header"
          x-amazon-apigateway-authtype = "awsSigv4"
        }
      }
    }
  })

  endpoint_configuration {
    types            = [var.endpoint_type]
    vpc_endpoint_ids = var.endpoint_type == "PRIVATE" && length(var.vpc_endpoint_ids) > 0 ? var.vpc_endpoint_ids : null
  }

  tags = local.tags
}

resource "aws_api_gateway_deployment" "this" {
  rest_api_id = aws_api_gateway_rest_api.this.id

  # Força novo deployment sempre que a definição OpenAPI mudar.
  # Mudança na resource policy também exige novo deployment para valer.
  triggers = merge(
    { redeployment = sha1(jsonencode(aws_api_gateway_rest_api.this.body)) },
    var.resource_policy != null ? { policy = sha1(var.resource_policy) } : {}
  )

  lifecycle {
    create_before_destroy = true
  }
}

# Log group dos access logs do stage (uma linha JSON por requisição).
# Retenção padrão de 90 dias (ajuste por ambiente). Criptografia padrão do
# CloudWatch Logs, sem CMK.
resource "aws_cloudwatch_log_group" "access" {
  name              = "/aws/apigateway/${var.environment}-${var.app_name}/access"
  retention_in_days = var.access_log_retention_days

  tags = local.tags
}

# O access log exige a role de CloudWatch configurada nas settings do API
# Gateway da conta e região (aws_api_gateway_account), criada fora do módulo.
resource "aws_api_gateway_stage" "this" {
  deployment_id = aws_api_gateway_deployment.this.id
  rest_api_id   = aws_api_gateway_rest_api.this.id
  stage_name    = var.environment

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.access.arn
    format = jsonencode({
      requestId          = "$context.requestId"
      extendedRequestId  = "$context.extendedRequestId"
      requestTime        = "$context.requestTime"
      httpMethod         = "$context.httpMethod"
      resourcePath       = "$context.resourcePath"
      status             = "$context.status"
      responseLength     = "$context.responseLength"
      responseLatency    = "$context.responseLatency"
      integrationStatus  = "$context.integration.status"
      integrationLatency = "$context.integration.latency"
      sourceIp           = "$context.identity.sourceIp"
      userAgent          = "$context.identity.userAgent"
      callerArn          = "$context.identity.userArn"
      vpceId             = "$context.identity.vpceId"
      errorMessage       = "$context.error.message"
    })
  }

  tags = local.tags
}

# Métricas detalhadas e throttling em todos os métodos do stage. Logs de
# execução ficam desligados (custo e risco de gravar payload); o access log
# acima cobre a trilha de auditoria.
resource "aws_api_gateway_method_settings" "all" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  stage_name  = aws_api_gateway_stage.this.stage_name
  method_path = "*/*"

  settings {
    metrics_enabled        = true
    logging_level          = "OFF"
    data_trace_enabled     = false
    throttling_burst_limit = var.throttle_settings != null ? var.throttle_settings.burst_limit : -1
    throttling_rate_limit  = var.throttle_settings != null ? var.throttle_settings.rate_limit : -1
  }
}

# ---------------------------------------------------------------------------
# Alarmes do CloudWatch (só com alarm_sns_topic_arn)
# ---------------------------------------------------------------------------

# Erros 5XX: falha da Lambda de backend ou da própria API.
resource "aws_cloudwatch_metric_alarm" "errors_5xx" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "APIGateway [${aws_api_gateway_rest_api.this.name}] 5XX Errors"
  alarm_description   = "Mais de ${var.alarm_5xx_threshold} respostas 5XX em 5 minutos na API ${aws_api_gateway_rest_api.this.name} (stage ${var.environment})."
  namespace           = "AWS/ApiGateway"
  metric_name         = "5XXError"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.alarm_5xx_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    ApiName = aws_api_gateway_rest_api.this.name
    Stage   = aws_api_gateway_stage.this.stage_name
  }

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []

  tags = local.tags
}

# Latência p99 de ponta a ponta (API Gateway + Lambda).
resource "aws_cloudwatch_metric_alarm" "latency_p99" {
  count = local.create_alarms ? 1 : 0

  alarm_name          = "APIGateway [${aws_api_gateway_rest_api.this.name}] Latency p99"
  alarm_description   = "Latencia p99 acima de ${var.alarm_latency_p99_ms} ms por 15 minutos na API ${aws_api_gateway_rest_api.this.name} (stage ${var.environment})."
  namespace           = "AWS/ApiGateway"
  metric_name         = "Latency"
  extended_statistic  = "p99"
  period              = 300
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.alarm_latency_p99_ms
  treat_missing_data  = "notBreaching"

  dimensions = {
    ApiName = aws_api_gateway_rest_api.this.name
    Stage   = aws_api_gateway_stage.this.stage_name
  }

  alarm_actions             = local.alarm_actions
  ok_actions                = local.alarm_actions
  insufficient_data_actions = []

  tags = local.tags
}

# ---------------------------------------------------------------------------
# Domínio customizado (opcional)
# ---------------------------------------------------------------------------
resource "aws_api_gateway_domain_name" "this" {
  count = local.create_custom_domain ? 1 : 0

  domain_name              = var.domain_name
  regional_certificate_arn = var.certificate_arn
  security_policy          = "TLS_1_2"

  endpoint_configuration {
    types = ["REGIONAL"]
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = var.certificate_arn != ""
      error_message = "certificate_arn é obrigatório quando domain_name for informado."
    }
    precondition {
      condition     = var.endpoint_type != "PRIVATE"
      error_message = "O domínio customizado do módulo é REGIONAL e não atende API PRIVATE; deixe domain_name vazio."
    }
  }
}

resource "aws_api_gateway_base_path_mapping" "this" {
  count = local.create_custom_domain ? 1 : 0

  api_id      = aws_api_gateway_rest_api.this.id
  stage_name  = aws_api_gateway_stage.this.stage_name
  domain_name = aws_api_gateway_domain_name.this[0].domain_name
}

# Permite que apenas esta API invoque a Lambda de backend.
resource "aws_lambda_permission" "api_gateway_invoke" {
  statement_id  = "AllowExecutionFromAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = var.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.this.execution_arn}/*/*"
}
