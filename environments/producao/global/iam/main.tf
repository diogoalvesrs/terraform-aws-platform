# Relação com a VPC: nenhuma (IAM é global). A role de deploy do GitHub Actions
# roda fora da VPC e por isso é exceção no perímetro de rede do ECR (stack ecr).
# A role orders-api em EC2 usa o SSM, que sai pelo NAT Gateway da VPC.

data "aws_caller_identity" "current" {}

locals {
  name       = "acme-${var.environment}"
  account_id = data.aws_caller_identity.current.account_id
  github_url = "token.actions.githubusercontent.com"
}

################################################################################
# Role de aplicação (orders-api em EC2) com policy e instance profile
################################################################################

resource "aws_iam_role" "orders_api" {
  name        = "${local.name}-orders-api"
  description = "Role da aplicacao orders-api executando em EC2"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "ec2.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })

  max_session_duration = 3600
}

# Menor privilégio: só lê os próprios parâmetros e segredos e publica na
# própria fila.
resource "aws_iam_role_policy" "orders_api" {
  name = "${local.name}-orders-api-access"
  role = aws_iam_role.orders_api.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "LerParametros"
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:GetParametersByPath"]
        Resource = "arn:aws:ssm:${var.app_region}:${local.account_id}:parameter/acme/${var.environment}/orders-api/*"
      },
      {
        # Segredo acme/<ambiente>/orders-api; o sufixo -* cobre os 6 caracteres
        # aleatorios que o Secrets Manager acrescenta ao ARN.
        Sid      = "LerSegredos"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
        Resource = "arn:aws:secretsmanager:${var.app_region}:${local.account_id}:secret:acme/${var.environment}/orders-api-*"
      },
      {
        Sid      = "PublicarNaFila"
        Effect   = "Allow"
        Action   = ["sqs:SendMessage", "sqs:GetQueueUrl"]
        Resource = "arn:aws:sqs:${var.app_region}:${local.account_id}:${local.name}-orders-*"
      }
    ]
  })
}

# Acesso pelo Session Manager no lugar de SSH com chave.
resource "aws_iam_role_policy_attachment" "orders_api_ssm" {
  role       = aws_iam_role.orders_api.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "orders_api" {
  name = "${local.name}-orders-api"
  role = aws_iam_role.orders_api.name
}

################################################################################
# OIDC do GitHub Actions e role de deploy (sem chave de acesso estática)
################################################################################

data "tls_certificate" "github" {
  url = "https://${local.github_url}/.well-known/openid-configuration"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.github_url}"
  client_id_list = ["sts.amazonaws.com"]
  thumbprint_list = distinct([
    for cert in data.tls_certificate.github.certificates : cert.sha1_fingerprint
  ])
}

resource "aws_iam_role" "github_deploy" {
  name        = "${local.name}-github-deploy"
  description = "Role assumida pelo GitHub Actions do repositorio ${var.github_repository} para publicar imagens e fazer deploy"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${local.github_url}:aud" = "sts.amazonaws.com"
          }
          StringLike = {
            "${local.github_url}:sub" = var.github_subject_patterns
          }
        }
      }
    ]
  })

  max_session_duration = 3600
}

resource "aws_iam_role_policy" "github_deploy" {
  name = "${local.name}-github-deploy-access"
  role = aws_iam_role.github_deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "EcrAutenticacao"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*" # a ação não aceita escopo por recurso
      },
      {
        Sid    = "EcrPublicarImagem"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeImages",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
        ]
        Resource = "arn:aws:ecr:${var.app_region}:${local.account_id}:repository/acme/orders-api"
      },
      {
        Sid      = "EksDescreverCluster"
        Effect   = "Allow"
        Action   = ["eks:DescribeCluster"]
        Resource = "arn:aws:eks:${var.app_region}:${local.account_id}:cluster/${local.name}-eks"
      }
    ]
  })
}
