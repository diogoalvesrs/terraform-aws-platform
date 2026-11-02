# ---------------------------------------------------------------------------
# Polling: os parâmetros SSM de AMI base do EKS são públicos da AWS e não emitem
# evento de mudança. O schedule é o único jeito de descobrir uma AMI base nova.
# A guarda de idempotência na Lambda deixa o polling ocioso barato (só faz build
# quando algo relevante mudou).
# ---------------------------------------------------------------------------
resource "aws_cloudwatch_event_rule" "schedule" {
  name                = "${local.name}-schedule"
  description         = "Dispara a orquestracao da esteira de hardening (descoberta de AMI base ou drift)"
  schedule_expression = var.schedule_expression

  tags = local.tags
}

resource "aws_cloudwatch_event_target" "schedule" {
  rule      = aws_cloudwatch_event_rule.schedule.name
  target_id = "${local.name}-schedule"
  arn       = aws_lambda_function.orchestrator.arn
}

resource "aws_lambda_permission" "allow_schedule" {
  statement_id  = "AllowExecutionFromEventBridgeSchedule"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.orchestrator.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.schedule.arn
}

# ---------------------------------------------------------------------------
# Conclusão de build: a mesma Lambda tagueia a AMI de saída e roda a retenção
# (AVAILABLE) ou avisa no Slack que a build falhou ou foi cancelada.
# ---------------------------------------------------------------------------
resource "aws_cloudwatch_event_rule" "build_complete" {
  name        = "${local.name}-build-complete"
  description = "Dispara o pos-processamento (tag da AMI e retencao, ou aviso de falha) quando uma build do Image Builder termina"

  event_pattern = jsonencode({
    source      = ["aws.imagebuilder"]
    detail-type = ["EC2 Image Builder Image State Change"]
    detail = {
      state = {
        status = ["AVAILABLE", "FAILED", "CANCELLED"]
      }
    }
  })

  tags = local.tags
}

resource "aws_cloudwatch_event_target" "build_complete" {
  rule      = aws_cloudwatch_event_rule.build_complete.name
  target_id = "${local.name}-build-complete"
  arn       = aws_lambda_function.orchestrator.arn
}

resource "aws_lambda_permission" "allow_build_complete" {
  statement_id  = "AllowExecutionFromEventBridgeBuildComplete"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.orchestrator.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.build_complete.arn
}
