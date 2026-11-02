data "aws_caller_identity" "current" {}

locals {
  account_id     = data.aws_caller_identity.current.account_id
  managed_by_tag = "crossplane"
  boundary_arn   = aws_iam_policy.crossplane_boundary.arn

  region_condition = {
    StringEquals = {
      "aws:RequestedRegion" = var.region
    }
  }

  tag_condition = {
    StringEquals = {
      "aws:ResourceTag/ManagedBy" = local.managed_by_tag
    }
  }

  tag_and_region_condition = {
    StringEquals = {
      "aws:ResourceTag/ManagedBy" = local.managed_by_tag
      "aws:RequestedRegion"       = var.region
    }
  }

  create_with_tag_and_region = {
    StringEquals = {
      "aws:RequestTag/ManagedBy" = local.managed_by_tag
      "aws:RequestedRegion"      = var.region
    }
  }

  # Zonas em que o Crossplane (e as roles filhas) pode alterar registros.
  # Lista vazia: nenhuma alteração de registro é liberada.
  route53_zone_arns = [for id in var.route53_zone_ids : "arn:aws:route53:::hostedzone/${id}"]

  route53_change_records_statements = length(var.route53_zone_ids) > 0 ? [
    {
      Effect   = "Allow"
      Action   = ["route53:ChangeResourceRecordSets"]
      Resource = local.route53_zone_arns
    },
  ] : []

  rds_resources = [
    "arn:aws:rds:${var.region}:${local.account_id}:db:*",
    "arn:aws:rds:${var.region}:${local.account_id}:subgrp:*",
    "arn:aws:rds:${var.region}:${local.account_id}:pg:*",
  ]

  ecr_boundary_statements = [
    {
      Sid      = "ECRAuthToken"
      Effect   = "Allow"
      Action   = ["ecr:GetAuthorizationToken"]
      Resource = "*"
    },
    {
      Sid    = "ECRPushPullTaggedRepositories"
      Effect = "Allow"
      Action = [
        "ecr:BatchCheckLayerAvailability",
        "ecr:InitiateLayerUpload",
        "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload",
        "ecr:PutImage",
        "ecr:BatchGetImage",
        "ecr:GetDownloadUrlForLayer",
        "ecr:DescribeImages",
        "ecr:ListImages",
        "ecr:DescribeRepositories",
      ]
      Resource  = "arn:aws:ecr:${var.region}:${local.account_id}:repository/*"
      Condition = local.tag_and_region_condition
    },
  ]
}

###############################################################################
# Permissions boundary
# Teto MÁXIMO de qualquer role criada pelo Crossplane. Roles filhas não podem
# exceder isto, independentemente das policies anexadas. Inclui Deny explícito
# em iam:* (roles filhas não mexem em IAM, o que evita escalada de privilégio).
###############################################################################
resource "aws_iam_policy" "crossplane_boundary" {
  name        = "CrossplaneBoundary-${var.cluster_name}"
  description = "Permissions boundary das roles criadas pelo Crossplane no cluster ${var.cluster_name}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Effect    = "Allow"
          Action    = ["ec2:CreateSecurityGroup", "ec2:CreateTags"]
          Resource  = "arn:aws:ec2:${var.region}:${local.account_id}:security-group/*"
          Condition = local.create_with_tag_and_region
        },
        {
          Effect = "Allow"
          Action = [
            "ec2:DeleteSecurityGroup",
            "ec2:AuthorizeSecurityGroupIngress",
            "ec2:RevokeSecurityGroupIngress",
            "ec2:AuthorizeSecurityGroupEgress",
            "ec2:RevokeSecurityGroupEgress",
            "ec2:DeleteTags",
          ]
          Resource  = "arn:aws:ec2:${var.region}:${local.account_id}:security-group/*"
          Condition = local.tag_and_region_condition
        },
        {
          Effect = "Allow"
          Action = [
            "ec2:AuthorizeSecurityGroupIngress",
            "ec2:RevokeSecurityGroupIngress",
            "ec2:AuthorizeSecurityGroupEgress",
            "ec2:RevokeSecurityGroupEgress",
          ]
          Resource  = "arn:aws:ec2:${var.region}:${local.account_id}:security-group-rule/*"
          Condition = local.region_condition
        },
        {
          Effect = "Allow"
          Action = [
            "ec2:DescribeSecurityGroups",
            "ec2:DescribeSecurityGroupRules",
            "ec2:DescribeTags",
            "ec2:DescribeVpcs",
            "ec2:DescribeSubnets",
            "ec2:DescribeNetworkInterfaces",
            "rds:DescribeDBInstances",
            "rds:DescribeDBSubnetGroups",
            "rds:DescribeDBParameterGroups",
            "rds:DescribeDBParameters",
            "rds:DescribeDBEngineVersions",
            "rds:DescribeOrderableDBInstanceOptions",
            "rds:ListTagsForResource",
          ]
          Resource  = "*"
          Condition = local.region_condition
        },
        {
          Effect = "Allow"
          Action = [
            "route53:ListResourceRecordSets",
            "route53:GetHostedZone",
            "route53:ListTagsForResource",
            "route53:ListTagsForResources",
          ]
          Resource = "arn:aws:route53:::hostedzone/*"
        },
        {
          Effect = "Allow"
          Action = [
            "eks:ListClusters",
            "route53:GetChange",
            "route53:ListHostedZones",
            "route53:ListHostedZonesByName",
            "s3:ListAllMyBuckets",
            "sns:ListTopics",
            "sqs:ListQueues",
          ]
          Resource = "*"
        },
        {
          Effect = "Allow"
          Action = [
            "eks:CreatePodIdentityAssociation",
            "eks:ListPodIdentityAssociations",
            "eks:DescribeCluster",
          ]
          Resource = "arn:aws:eks:${var.region}:${local.account_id}:cluster/${var.cluster_name}"
        },
        {
          Effect = "Allow"
          Action = [
            "eks:DeletePodIdentityAssociation",
            "eks:DescribePodIdentityAssociation",
            "eks:UpdatePodIdentityAssociation",
            "eks:TagResource",
            "eks:UntagResource",
          ]
          Resource = "arn:aws:eks:${var.region}:${local.account_id}:podidentityassociation/${var.cluster_name}/*"
        },
        {
          Effect = "Allow"
          Action = [
            "s3:CreateBucket",
            "s3:DeleteBucket",
            "s3:GetBucketLocation",
            "s3:GetBucketTagging",
            "s3:PutBucketTagging",
            "s3:GetBucketVersioning",
            "s3:PutBucketVersioning",
            "s3:GetEncryptionConfiguration",
            "s3:PutEncryptionConfiguration",
            "s3:GetLifecycleConfiguration",
            "s3:PutLifecycleConfiguration",
            "s3:GetBucketPublicAccessBlock",
            "s3:PutBucketPublicAccessBlock",
            "s3:ListBucket",
            "s3:ListBucketMultipartUploads",
            "s3:GetObject",
            "s3:PutObject",
            "s3:DeleteObject",
            "s3:AbortMultipartUpload",
            "s3:ListMultipartUploadParts",
          ]
          Resource = [
            "arn:aws:s3:::crossplane-*",
            "arn:aws:s3:::crossplane-*/*",
          ]
          Condition = local.region_condition
        },
        {
          Effect = "Allow"
          Action = [
            "sqs:CreateQueue",
            "sqs:DeleteQueue",
            "sqs:GetQueueAttributes",
            "sqs:SetQueueAttributes",
            "sqs:GetQueueUrl",
            "sqs:ListQueueTags",
            "sqs:TagQueue",
            "sqs:UntagQueue",
            "sqs:SendMessage",
            "sqs:ReceiveMessage",
            "sqs:DeleteMessage",
            "sqs:ChangeMessageVisibility",
            "sns:CreateTopic",
            "sns:DeleteTopic",
            "sns:GetTopicAttributes",
            "sns:SetTopicAttributes",
            "sns:ListTagsForResource",
            "sns:TagResource",
            "sns:UntagResource",
            "sns:Publish",
            "sns:Subscribe",
            "sns:Unsubscribe",
            "sns:GetSubscriptionAttributes",
            "sns:SetSubscriptionAttributes",
            "sns:ListSubscriptionsByTopic",
          ]
          Resource = [
            "arn:aws:sqs:${var.region}:${local.account_id}:crossplane-*",
            "arn:aws:sns:${var.region}:${local.account_id}:crossplane-*",
          ]
          Condition = local.region_condition
        },
      ],
      local.route53_change_records_statements,
      # Buckets externos (ex.: data lake em outra conta) com leitura liberada.
      length(var.datalake_read_buckets) > 0 ? [
        {
          Effect = "Allow"
          Action = ["s3:GetObject", "s3:ListBucket", "s3:GetBucketLocation"]
          Resource = concat(
            [for b in var.datalake_read_buckets : "arn:aws:s3:::${b}"],
            [for b in var.datalake_read_buckets : "arn:aws:s3:::${b}/*"]
          )
        },
      ] : [],
      # Buckets externos com escrita liberada.
      length(var.datalake_write_buckets) > 0 ? [
        {
          Effect   = "Allow"
          Action   = ["s3:PutObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
          Resource = [for b in var.datalake_write_buckets : "arn:aws:s3:::${b}/*"]
        },
      ] : [],
      # Roles exatas que as roles filhas podem assumir.
      length(var.assume_role_targets) > 0 ? [
        {
          Effect   = "Allow"
          Action   = ["sts:AssumeRole", "sts:TagSession"]
          Resource = var.assume_role_targets
        },
      ] : [],
      [
        {
          Effect = "Allow"
          Action = [
            "rds:CreateDBInstance",
            "rds:CreateDBSubnetGroup",
            "rds:CreateDBParameterGroup",
            "rds:AddTagsToResource",
          ]
          Resource  = local.rds_resources
          Condition = local.create_with_tag_and_region
        },
        {
          Effect = "Allow"
          Action = [
            "rds:CreateDBSnapshot",
            "rds:DeleteDBInstance",
            "rds:ModifyDBInstance",
            "rds:DeleteDBSubnetGroup",
            "rds:ModifyDBSubnetGroup",
            "rds:DeleteDBParameterGroup",
            "rds:ModifyDBParameterGroup",
            "rds:ResetDBParameterGroup",
            "rds:AddTagsToResource",
            "rds:RemoveTagsFromResource",
          ]
          Resource  = local.rds_resources
          Condition = local.tag_and_region_condition
        },
        {
          Effect    = "Allow"
          Action    = ["rds:CreateDBSnapshot"]
          Resource  = ["arn:aws:rds:${var.region}:${local.account_id}:snapshot:crossplane-*"]
          Condition = local.region_condition
        },
      ],
      [for statement in local.ecr_boundary_statements : statement if var.enable_ecr],
      [
        {
          Effect   = "Deny"
          Action   = ["iam:*"]
          Resource = "*"
        },
      ]
    )
  })

  tags = var.tags
}

###############################################################################
# Role do controller Crossplane (via EKS Pod Identity)
# NÃO tem boundary anexado: é a role "mãe", que cria as filhas. As policies
# abaixo definem o que o controller pode fazer diretamente na API da AWS.
###############################################################################
resource "aws_iam_role" "crossplane" {
  name = "CrossplaneAWSRole-${var.cluster_name}"

  # Só o Pod Identity deste cluster, nesta conta, assume a role (evita confused
  # deputy a partir de outro cluster).
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "pods.eks.amazonaws.com"
      }
      Action = ["sts:AssumeRole", "sts:TagSession"]
      Condition = {
        StringEquals = {
          "aws:SourceAccount" = local.account_id
        }
        ArnEquals = {
          "aws:SourceArn" = "arn:aws:eks:${var.region}:${local.account_id}:cluster/${var.cluster_name}"
        }
      }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "ec2" {
  name = "crossplane-ec2"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = ["ec2:CreateSecurityGroup", "ec2:CreateTags"]
        Resource  = "arn:aws:ec2:${var.region}:${local.account_id}:security-group/*"
        Condition = local.create_with_tag_and_region
      },
      {
        Effect    = "Allow"
        Action    = ["ec2:CreateSecurityGroup"]
        Resource  = "arn:aws:ec2:${var.region}:${local.account_id}:vpc/*"
        Condition = local.region_condition
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:DeleteSecurityGroup",
          "ec2:AuthorizeSecurityGroupIngress",
          "ec2:RevokeSecurityGroupIngress",
          "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupEgress",
          "ec2:ModifySecurityGroupRules",
          "ec2:CreateTags",
          "ec2:DeleteTags",
        ]
        Resource  = "arn:aws:ec2:${var.region}:${local.account_id}:security-group/*"
        Condition = local.tag_and_region_condition
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:AuthorizeSecurityGroupIngress",
          "ec2:RevokeSecurityGroupIngress",
          "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupEgress",
          "ec2:ModifySecurityGroupRules",
          "ec2:CreateTags",
          "ec2:DeleteTags",
        ]
        Resource  = "arn:aws:ec2:${var.region}:${local.account_id}:security-group-rule/*"
        Condition = local.region_condition
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeSecurityGroups",
          "ec2:DescribeSecurityGroupRules",
          "ec2:DescribeTags",
          "ec2:DescribeVpcs",
          "ec2:DescribeSubnets",
          "ec2:DescribeNetworkInterfaces",
        ]
        Resource  = "*"
        Condition = local.region_condition
      },
    ]
  })
}

resource "aws_iam_role_policy" "route53" {
  name = "crossplane-route53"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Effect = "Allow"
        Action = [
          "route53:CreateHostedZone",
          "route53:DeleteHostedZone",
          "route53:UpdateHostedZoneComment",
          "route53:AssociateVPCWithHostedZone",
          "route53:DisassociateVPCFromHostedZone",
          "route53:CreateVPCAssociationAuthorization",
          "route53:DeleteVPCAssociationAuthorization",
        ]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["route53:ListResourceRecordSets"]
        Resource = "arn:aws:route53:::hostedzone/*"
      },
      {
        Effect = "Allow"
        Action = [
          "route53:GetHostedZone",
          "route53:GetChange",
          "route53:ListHostedZones",
          "route53:ListHostedZonesByName",
          "route53:ListHostedZonesByVPC",
          "route53:ListTagsForResource",
          "route53:ChangeTagsForResource",
          "route53:ListVPCAssociationAuthorizations",
          "route53:GetVPCAssociationAuthorization",
        ]
        Resource = "*"
      },
      ],
      # Alteração de registros só nas zonas de var.route53_zone_ids. Zonas que o
      # próprio Crossplane criar precisam entrar nessa lista para receber registros.
      local.route53_change_records_statements
    )
  })
}

resource "aws_iam_role_policy" "acm" {
  name = "crossplane-acm"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "acm:RequestCertificate",
          "acm:DeleteCertificate",
          "acm:UpdateCertificateOptions",
          "acm:AddTagsToCertificate",
          "acm:RemoveTagsFromCertificate",
        ]
        Resource  = "arn:aws:acm:${var.region}:${local.account_id}:certificate/*"
        Condition = local.region_condition
      },
      {
        Effect = "Allow"
        Action = [
          "acm:DescribeCertificate",
          "acm:ListCertificates",
          "acm:ListTagsForCertificate",
          "acm:GetCertificate",
        ]
        Resource  = "*"
        Condition = local.region_condition
      },
    ]
  })
}

# Criação de roles filhas: só com prefixo crossplane-, tag ManagedBy e o
# permissions boundary deste módulo. Ninguém pode remover ou trocar o boundary.
resource "aws_iam_role_policy" "iam" {
  name = "crossplane-iam"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["iam:CreateRole"]
        Resource = "arn:aws:iam::${local.account_id}:role/crossplane-*"
        Condition = {
          StringEquals = {
            "iam:PermissionsBoundary"  = local.boundary_arn
            "aws:RequestTag/ManagedBy" = local.managed_by_tag
          }
        }
      },
      {
        Effect = "Allow"
        Action = [
          "iam:DeleteRole",
          "iam:UpdateRole",
          "iam:UpdateAssumeRolePolicy",
          "iam:TagRole",
          "iam:UntagRole",
        ]
        Resource  = "arn:aws:iam::${local.account_id}:role/crossplane-*"
        Condition = local.tag_condition
      },
      {
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:ListAttachedRolePolicies",
          "iam:ListRolePolicies",
          "iam:ListRoleTags",
          "iam:ListInstanceProfilesForRole",
        ]
        Resource = "arn:aws:iam::${local.account_id}:role/*"
      },
      {
        Effect = "Allow"
        Action = [
          "iam:PutRolePolicy",
          "iam:GetRolePolicy",
          "iam:DeleteRolePolicy",
          "iam:AttachRolePolicy",
          "iam:DetachRolePolicy",
        ]
        Resource  = "arn:aws:iam::${local.account_id}:role/*"
        Condition = local.tag_condition
      },
      {
        Effect   = "Allow"
        Action   = ["iam:PassRole"]
        Resource = [for prefix in var.passable_role_prefixes : "arn:aws:iam::${local.account_id}:role/${prefix}*"]
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "pods.eks.amazonaws.com"
          }
        }
      },
      {
        Effect   = "Deny"
        Action   = ["iam:DeleteRolePermissionsBoundary", "iam:PutRolePermissionsBoundary"]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy" "eks" {
  name = "crossplane-eks"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "eks:CreatePodIdentityAssociation",
          "eks:ListPodIdentityAssociations",
          "eks:DescribeCluster",
        ]
        Resource = "arn:aws:eks:${var.region}:${local.account_id}:cluster/${var.cluster_name}"
      },
      {
        Effect = "Allow"
        Action = [
          "eks:DeletePodIdentityAssociation",
          "eks:DescribePodIdentityAssociation",
          "eks:UpdatePodIdentityAssociation",
          "eks:TagResource",
          "eks:UntagResource",
        ]
        Resource = "arn:aws:eks:${var.region}:${local.account_id}:podidentityassociation/${var.cluster_name}/*"
      },
      {
        Effect   = "Allow"
        Action   = ["eks:ListClusters"]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy" "s3" {
  name = "crossplane-s3"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = ["s3:CreateBucket"]
        Resource  = "arn:aws:s3:::crossplane-*"
        Condition = local.region_condition
      },
      {
        Effect      = "Deny"
        Action      = ["s3:CreateBucket"]
        NotResource = ["arn:aws:s3:::crossplane-*"]
      },
      {
        Effect = "Allow"
        Action = ["s3:*"]
        Resource = [
          "arn:aws:s3:::crossplane-*",
          "arn:aws:s3:::crossplane-*/*",
        ]
        Condition = local.region_condition
      },
      {
        Effect   = "Allow"
        Action   = ["s3:ListAllMyBuckets"]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy" "sqs" {
  name = "crossplane-sqs"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = ["sqs:CreateQueue"]
        Resource  = "arn:aws:sqs:${var.region}:${local.account_id}:crossplane-*"
        Condition = local.region_condition
      },
      {
        Effect      = "Deny"
        Action      = ["sqs:CreateQueue"]
        NotResource = ["arn:aws:sqs:${var.region}:${local.account_id}:crossplane-*"]
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:DeleteQueue",
          "sqs:GetQueueAttributes",
          "sqs:SetQueueAttributes",
          "sqs:GetQueueUrl",
          "sqs:ListQueueTags",
          "sqs:TagQueue",
          "sqs:UntagQueue",
        ]
        Resource  = "arn:aws:sqs:${var.region}:${local.account_id}:crossplane-*"
        Condition = local.region_condition
      },
      {
        Effect   = "Allow"
        Action   = ["sqs:ListQueues"]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy" "sns" {
  name = "crossplane-sns"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = ["sns:CreateTopic"]
        Resource  = "arn:aws:sns:${var.region}:${local.account_id}:crossplane-*"
        Condition = local.region_condition
      },
      {
        Effect      = "Deny"
        Action      = ["sns:CreateTopic"]
        NotResource = ["arn:aws:sns:${var.region}:${local.account_id}:crossplane-*"]
      },
      {
        Effect = "Allow"
        Action = [
          "sns:DeleteTopic",
          "sns:GetTopicAttributes",
          "sns:SetTopicAttributes",
          "sns:ListTagsForResource",
          "sns:TagResource",
          "sns:UntagResource",
          "sns:Subscribe",
          "sns:Unsubscribe",
          "sns:GetSubscriptionAttributes",
          "sns:SetSubscriptionAttributes",
          "sns:ListSubscriptionsByTopic",
        ]
        Resource  = "arn:aws:sns:${var.region}:${local.account_id}:crossplane-*"
        Condition = local.region_condition
      },
      {
        Effect   = "Allow"
        Action   = ["sns:ListTopics"]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy" "rds" {
  name = "crossplane-rds"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "rds:CreateDBInstance",
          "rds:CreateDBSubnetGroup",
          "rds:CreateDBParameterGroup",
          "rds:AddTagsToResource",
        ]
        Resource  = local.rds_resources
        Condition = local.create_with_tag_and_region
      },
      {
        Effect = "Allow"
        Action = [
          "rds:CreateDBSnapshot",
          "rds:DeleteDBInstance",
          "rds:ModifyDBInstance",
          "rds:DeleteDBSubnetGroup",
          "rds:ModifyDBSubnetGroup",
          "rds:DeleteDBParameterGroup",
          "rds:ModifyDBParameterGroup",
          "rds:ResetDBParameterGroup",
          "rds:AddTagsToResource",
          "rds:RemoveTagsFromResource",
        ]
        Resource  = local.rds_resources
        Condition = local.tag_and_region_condition
      },
      {
        Effect    = "Allow"
        Action    = ["rds:CreateDBSnapshot"]
        Resource  = ["arn:aws:rds:${var.region}:${local.account_id}:snapshot:crossplane-*"]
        Condition = local.region_condition
      },
      {
        # Option groups e parameter groups default da AWS (não têm tag ManagedBy).
        Effect = "Allow"
        Action = ["rds:CreateDBInstance", "rds:ModifyDBInstance"]
        Resource = [
          "arn:aws:rds:${var.region}:${local.account_id}:og:default:*",
          "arn:aws:rds:${var.region}:${local.account_id}:pg:default.*",
        ]
        Condition = local.region_condition
      },
      {
        Effect = "Allow"
        Action = [
          "rds:DescribeDBInstances",
          "rds:DescribeDBSubnetGroups",
          "rds:DescribeDBParameterGroups",
          "rds:DescribeDBParameters",
          "rds:DescribeDBEngineVersions",
          "rds:DescribeOrderableDBInstanceOptions",
          "rds:ListTagsForResource",
        ]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy" "ecr" {
  count = var.enable_ecr ? 1 : 0

  name = "crossplane-ecr"
  role = aws_iam_role.crossplane.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = ["ecr:CreateRepository"]
        Resource  = "*"
        Condition = local.create_with_tag_and_region
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:DeleteRepository",
          "ecr:SetRepositoryPolicy",
          "ecr:DeleteRepositoryPolicy",
          "ecr:PutLifecyclePolicy",
          "ecr:DeleteLifecyclePolicy",
          "ecr:PutImageScanningConfiguration",
          "ecr:PutImageTagMutability",
          "ecr:TagResource",
          "ecr:UntagResource",
        ]
        Resource  = "*"
        Condition = local.tag_condition
      },
      {
        Effect    = "Allow"
        Action    = ["ecr:Describe*", "ecr:Get*", "ecr:List*"]
        Resource  = "*"
        Condition = local.region_condition
      },
    ]
  })
}

resource "aws_eks_pod_identity_association" "crossplane" {
  cluster_name    = var.cluster_name
  namespace       = var.namespace
  service_account = var.service_account
  role_arn        = aws_iam_role.crossplane.arn

  tags = var.tags
}
