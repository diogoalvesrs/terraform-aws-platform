# ---------------------------------------------------------------------------
# Role da instância de build do Image Builder
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "build_instance_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "build_instance" {
  name               = "${local.name}-build-instance"
  assume_role_policy = data.aws_iam_policy_document.build_instance_trust.json

  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "build_instance_core" {
  role       = aws_iam_role.build_instance.name
  policy_arn = "arn:aws:iam::aws:policy/EC2InstanceProfileForImageBuilder"
}

resource "aws_iam_role_policy_attachment" "build_instance_ssm" {
  role       = aws_iam_role.build_instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "build_instance_exec" {
  statement {
    sid       = "ReadHardeningScript"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${local.bucket_arn}/${local.script_key}"]
  }

  statement {
    sid       = "WriteImageBuilderLogs"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${local.bucket_arn}/image-builder-logs/*"]
  }
}

resource "aws_iam_role_policy" "build_instance_exec" {
  name   = "${local.name}-build-instance-exec"
  role   = aws_iam_role.build_instance.id
  policy = data.aws_iam_policy_document.build_instance_exec.json
}

resource "aws_iam_instance_profile" "build_instance" {
  name = "${local.name}-build-instance"
  role = aws_iam_role.build_instance.name

  tags = local.tags
}

# ---------------------------------------------------------------------------
# Role da Lambda orquestradora
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "lambda_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${local.name}-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json

  tags = local.tags
}

# ---------------------------------------------------------------------------
# Permissões da Lambda:
#   - eks:DescribeCluster: descobrir a versão atual do cluster alvo
#   - ssm:GetParameter: resolver a AMI base recomendada por versão do EKS
#   - imagebuilder:*: criar/listar recipes, disparar builds, ler estado e tags
#   - ec2:Describe*: idempotência e retenção
#   - ec2:CreateTags: tagueamento da AMI de saída e dos seus snapshots, restrito
#     pela tag pipeline
#   - ec2:DeregisterImage/DeleteSnapshot: restritos pela tag pipeline, para a
#     Lambda nunca apagar nada fora do escopo desta esteira
#   - ec2:DescribeLaunchTemplate*/DescribeInstances: proteção antes de apagar AMI
#     ainda referenciada por launch template ou em uso por instância (Karpenter)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "lambda_exec" {
  statement {
    sid       = "CloudWatchLogs"
    effect    = "Allow"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.lambda.arn}:*"]
  }

  statement {
    sid       = "DescribeEksCluster"
    effect    = "Allow"
    actions   = ["eks:DescribeCluster"]
    resources = ["arn:aws:eks:${var.region}:${data.aws_caller_identity.current.account_id}:cluster/${var.eks_cluster_name}"]
  }

  statement {
    sid       = "ReadEksAmiSsmParameter"
    effect    = "Allow"
    actions   = ["ssm:GetParameter"]
    resources = ["arn:aws:ssm:${var.region}::parameter/aws/service/eks/optimized-ami/*"]
  }

  statement {
    sid       = "AllowImageBuilderServiceLinkedRole"
    effect    = "Allow"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/imagebuilder.amazonaws.com/AWSServiceRoleForImageBuilder"]

    condition {
      test     = "StringEquals"
      variable = "iam:AWSServiceName"
      values   = ["imagebuilder.amazonaws.com"]
    }
  }

  statement {
    sid    = "ImageBuilderManage"
    effect = "Allow"
    actions = [
      "imagebuilder:GetComponent",
      "imagebuilder:ListImageRecipes",
      "imagebuilder:GetImageRecipe",
      "imagebuilder:CreateImageRecipe",
      "imagebuilder:DeleteImageRecipe", # libera o component antigo no bump de versão
      "imagebuilder:CreateImage",
      "imagebuilder:GetImage",
      "imagebuilder:ListImages",
      "imagebuilder:ListImageBuildVersions",
      "imagebuilder:ListTagsForResource",
      "imagebuilder:TagResource",
      "imagebuilder:GetInfrastructureConfiguration",
      "imagebuilder:GetDistributionConfiguration",
      "imagebuilder:CreateDistributionConfiguration",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "Ec2Read"
    effect = "Allow"
    actions = [
      "ec2:DescribeImages",
      "ec2:DescribeInstances",
      "ec2:DescribeSnapshots",
      "ec2:DescribeLaunchTemplates",
      "ec2:DescribeLaunchTemplateVersions",
    ]
    resources = ["*"]
  }

  # Tags só em AMIs que já saem do Image Builder com a tag pipeline desta esteira
  # (vem de local.tags, usado como amiTags na distribution configuration).
  statement {
    sid       = "Ec2TagOwnAmis"
    effect    = "Allow"
    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:${var.region}::image/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/pipeline"
      values   = [var.name_prefix]
    }
  }

  # Os snapshots da AMI saem do Image Builder sem tags, então não há marca prévia
  # para conferir. A Lambda só pode taguear snapshot se a própria requisição
  # gravar a tag pipeline desta esteira, junto com as demais tags da AMI.
  statement {
    sid       = "Ec2TagAmiSnapshots"
    effect    = "Allow"
    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:${var.region}::snapshot/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/pipeline"
      values   = [var.name_prefix]
    }
  }

  statement {
    sid       = "Ec2DeleteOldHardenedAmis"
    effect    = "Allow"
    actions   = ["ec2:DeregisterImage", "ec2:DeleteSnapshot"]
    resources = ["*"]

    # Tag "pipeline" (e não "ManagedBy", que já indica IaC) limita a exclusão
    # às AMIs desta esteira.
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/pipeline"
      values   = [var.name_prefix]
    }
  }

  dynamic "statement" {
    for_each = var.slack_notifications_enabled ? [1] : []
    content {
      sid       = "ReadSlackWebhookSecret"
      effect    = "Allow"
      actions   = ["secretsmanager:GetSecretValue"]
      resources = [aws_secretsmanager_secret.slack_webhook[0].arn]
    }
  }
}

resource "aws_iam_role_policy" "lambda_exec" {
  name   = "${local.name}-lambda-exec"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda_exec.json
}
