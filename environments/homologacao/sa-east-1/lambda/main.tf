# Funcao simples do servico notifications, usada como backend da stack
# api-gateway. O codigo de exemplo fica em src/ e e empacotado pelo proprio
# Terraform; em um servico real o zip viria do pipeline da aplicacao.
# A funcao roda dentro da VPC (camada app), sem IP publico. Hoje ela nao chama
# APIs da AWS; se passar a chamar, o trafego sai pelo NAT unico do ambiente.
locals {
  function_name = "acme-homologacao-notifications-api"
}

# Tags FinOps padronizadas (Owner, Environment, Service, Workload, CostCenter).
module "finops_tags" {
  source = "../../../../modules/finops-tags"

  finops_owner       = var.finops_owner
  finops_env         = var.finops_env
  raw_environment    = var.environment
  finops_service     = "notifications"
  finops_workload    = "notifications"
  finops_cost_center = var.finops_cost_center
  identifier         = local.function_name
}

data "archive_file" "this" {
  type        = "zip"
  source_dir  = "${path.module}/src"
  output_path = "${path.module}/build/${local.function_name}.zip"
}

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${local.function_name}-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json

  tags = module.finops_tags.tags
}

# Logs no CloudWatch e criação/remoção das interfaces de rede (ENI) na VPC.
# Inclui tudo o que a AWSLambdaBasicExecutionRole dava.
resource "aws_iam_role_policy_attachment" "vpc_access_execution" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# Sem regra de entrada (a Lambda não recebe conexões; o API Gateway invoca pela
# API da AWS). Saída só HTTPS para dentro da VPC: a função não chama nada fora
# dela. Se passar a chamar APIs da AWS, libere HTTPS para 0.0.0.0/0 (sai pelo NAT;
# a NACL da camada app já limita a 443) ou, para S3 e DynamoDB, para o prefix list
# do endpoint de gateway.
resource "aws_security_group" "lambda" {
  name = "${local.function_name}-lambda"
  # A descrição antiga fica: mudar description recria o security group.
  description = "Lambda ${local.function_name}: saida HTTPS para os VPC endpoints"
  vpc_id      = data.terraform_remote_state.network.outputs.vpc_id

  tags = merge(module.finops_tags.tags, {
    Name = "${local.function_name}-lambda"
  })
}

resource "aws_vpc_security_group_egress_rule" "lambda_https_vpc" {
  security_group_id = aws_security_group.lambda.id
  description       = "HTTPS dentro da VPC"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = data.terraform_remote_state.network.outputs.vpc_cidr
}

# Log group criado antes da funcao para controlar a retencao (90 dias em
# producao, 7 em homologacao).
resource "aws_cloudwatch_log_group" "this" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = var.log_retention_days

  tags = module.finops_tags.tags
}

resource "aws_lambda_function" "this" {
  function_name    = local.function_name
  description      = "Endpoint HTTP de exemplo do servico notifications"
  role             = aws_iam_role.this.arn
  runtime          = "python3.12"
  handler          = "handler.lambda_handler"
  architectures    = ["arm64"]
  memory_size      = var.memory_size
  timeout          = 10
  filename         = data.archive_file.this.output_path
  source_code_hash = data.archive_file.this.output_base64sha256

  vpc_config {
    subnet_ids         = data.terraform_remote_state.network.outputs.app_subnet_ids
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = {
      ENVIRONMENT = var.environment
      LOG_LEVEL   = var.log_level
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.vpc_access_execution,
    aws_cloudwatch_log_group.this,
  ]

  tags = module.finops_tags.tags
}

################################################################################
# Alarmes (topico de alertas da stack monitoring)
################################################################################

# Qualquer erro de invocacao (excecao no handler, timeout, falta de memoria).
resource "aws_cloudwatch_metric_alarm" "errors" {
  alarm_name          = "Lambda [${local.function_name}] Errors"
  alarm_description   = "A funcao ${local.function_name} teve erros de invocacao em 5 minutos."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.errors_alarm_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = aws_lambda_function.this.function_name
  }

  alarm_actions             = [data.terraform_remote_state.monitoring.outputs.alerts_topic_arn]
  ok_actions                = [data.terraform_remote_state.monitoring.outputs.alerts_topic_arn]
  insufficient_data_actions = []

  tags = module.finops_tags.tags
}

# Invocacoes recusadas por limite de concorrencia.
resource "aws_cloudwatch_metric_alarm" "throttles" {
  alarm_name          = "Lambda [${local.function_name}] Throttles"
  alarm_description   = "A funcao ${local.function_name} teve invocacoes limitadas (throttle) em 5 minutos."
  namespace           = "AWS/Lambda"
  metric_name         = "Throttles"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = aws_lambda_function.this.function_name
  }

  alarm_actions             = [data.terraform_remote_state.monitoring.outputs.alerts_topic_arn]
  ok_actions                = [data.terraform_remote_state.monitoring.outputs.alerts_topic_arn]
  insufficient_data_actions = []

  tags = module.finops_tags.tags
}
