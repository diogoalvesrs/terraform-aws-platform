################################################################################
# Organização
################################################################################

resource "aws_organizations_organization" "this" {
  feature_set = "ALL"

  aws_service_access_principals = [
    "cloudtrail.amazonaws.com",
    "guardduty.amazonaws.com",
    "sso.amazonaws.com",
  ]

  enabled_policy_types = ["SERVICE_CONTROL_POLICY"]

  # Apagar a organização desfaz contas, SCPs e o trail organizacional.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_organizational_unit" "workloads" {
  name      = "workloads"
  parent_id = aws_organizations_organization.this.roots[0].id
}

################################################################################
# Contas de workload
################################################################################

resource "aws_organizations_account" "workload" {
  for_each = var.workload_accounts

  name      = each.value.name
  email     = each.value.email
  parent_id = aws_organizations_organizational_unit.workloads.id

  # Role que a conta de gerenciamento assume na conta nova.
  role_name = "OrganizationAccountAccessRole"

  # Fechar conta é irreversível por 90 dias: nunca por um destroy acidental.
  close_on_deletion = false

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name]
  }
}

################################################################################
# SCP de exemplo: guarda-corpos para as contas de workload
################################################################################

resource "aws_organizations_policy" "workload_guardrails" {
  name        = "acme-workload-guardrails"
  description = "Bloqueia regioes nao usadas, uso do root, sair da organizacao e desligar trilhas de auditoria e deteccao"
  type        = "SERVICE_CONTROL_POLICY"

  # Internet Gateway não é bloqueado: a VPC usa IGW na subnet pública do NAT.
  content = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "NegarSairDaOrganizacao"
        Effect   = "Deny"
        Action   = ["organizations:LeaveOrganization"]
        Resource = "*"
      },
      {
        Sid    = "NegarDesligarCloudTrail"
        Effect = "Deny"
        Action = [
          "cloudtrail:StopLogging",
          "cloudtrail:DeleteTrail",
          "cloudtrail:UpdateTrail",
          "cloudtrail:PutEventSelectors",
        ]
        Resource = "*"
      },
      {
        # Vale desde já, mesmo com GuardDuty e Config ainda em decisão: quando
        # forem ligados, ninguém na conta de workload consegue desligá-los. A
        # OrganizationAccountAccessRole fica de fora para manutenção a partir da
        # conta de gerenciamento. Roles vinculadas a serviço não passam por SCP.
        Sid    = "NegarDesligarDeteccaoELogs"
        Effect = "Deny"
        Action = [
          "guardduty:DeleteDetector",
          "guardduty:UpdateDetector",
          "guardduty:DisassociateFromMasterAccount",
          "guardduty:DisassociateFromAdministratorAccount",
          "guardduty:DeleteMembers",
          "guardduty:DisassociateMembers",
          "guardduty:StopMonitoringMembers",
          "config:DeleteConfigurationRecorder",
          "config:StopConfigurationRecorder",
          "config:DeleteDeliveryChannel",
          "config:DeleteConfigurationAggregator",
          "config:DeleteAggregationAuthorization",
          "ec2:DeleteFlowLogs",
        ]
        Resource = "*"
        Condition = {
          ArnNotLike = {
            "aws:PrincipalArn" = "arn:aws:iam::*:role/OrganizationAccountAccessRole"
          }
        }
      },
      {
        # Root das contas de workload não é usado no dia a dia.
        Sid      = "NegarUsoDoRoot"
        Effect   = "Deny"
        Action   = "*"
        Resource = "*"
        Condition = {
          ArnLike = {
            "aws:PrincipalArn" = "arn:aws:iam::*:root"
          }
        }
      },
      {
        Sid    = "NegarRegioesNaoUsadas"
        Effect = "Deny"
        # Serviços globais ficam de fora para não quebrar IAM, Route 53 e afins.
        NotAction = [
          "iam:*",
          "organizations:*",
          "route53:*",
          "cloudfront:*",
          "support:*",
          "sts:*",
          "budgets:*",
          "ce:*",
        ]
        Resource = "*"
        Condition = {
          StringNotEquals = { "aws:RequestedRegion" = var.allowed_regions }
        }
      }
    ]
  })
}

resource "aws_organizations_policy_attachment" "workload_guardrails" {
  policy_id = aws_organizations_policy.workload_guardrails.id
  target_id = aws_organizations_organizational_unit.workloads.id
}
