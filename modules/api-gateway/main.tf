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
# integração aws_proxy com a mesma Lambda. private = true exige API key.
# ---------------------------------------------------------------------------
resource "aws_api_gateway_rest_api" "this" {
  name                         = "${var.environment}-${var.app_name}"
  description                  = var.description
  disable_execute_api_endpoint = var.disable_execute_api_endpoint
  put_rest_api_mode            = "overwrite"

  body = jsonencode({
    openapi = "3.0.1"
    info = {
      title   = "${var.environment}-${var.app_name}"
      version = "1.0"
    }
    paths = {
      for path, methods in var.api_endpoints : path => merge({
        for method, options in methods : lower(method) => {
          security = try(options.private, false) ? [{ api_key = [] }] : []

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
        api_key = {
          type = "apiKey"
          name = "x-api-key"
          in   = "header"
        }
      }
    }
  })

  endpoint_configuration {
    types = [var.endpoint_type]
  }

  tags = local.tags
}

resource "aws_api_gateway_deployment" "this" {
  rest_api_id = aws_api_gateway_rest_api.this.id

  # Força novo deployment sempre que a definição OpenAPI mudar.
  triggers = {
    redeployment = sha1(jsonencode(aws_api_gateway_rest_api.this.body))
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_stage" "this" {
  deployment_id = aws_api_gateway_deployment.this.id
  rest_api_id   = aws_api_gateway_rest_api.this.id
  stage_name    = var.environment

  tags = local.tags
}

# ---------------------------------------------------------------------------
# API key + usage plan (usados pelos endpoints com private = true)
# ---------------------------------------------------------------------------
resource "aws_api_gateway_api_key" "this" {
  name    = "${var.app_name}-${var.environment}"
  enabled = true

  tags = local.tags
}

resource "aws_api_gateway_usage_plan" "this" {
  name = "${var.app_name}-${var.environment}"

  api_stages {
    api_id = aws_api_gateway_rest_api.this.id
    stage  = aws_api_gateway_stage.this.stage_name
  }

  dynamic "throttle_settings" {
    for_each = var.throttle_settings != null ? [var.throttle_settings] : []
    content {
      burst_limit = throttle_settings.value.burst_limit
      rate_limit  = throttle_settings.value.rate_limit
    }
  }

  tags = local.tags
}

resource "aws_api_gateway_usage_plan_key" "this" {
  key_id        = aws_api_gateway_api_key.this.id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.this.id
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
