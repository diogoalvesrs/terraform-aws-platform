# VPC com as cargas só em subnets privadas.
# Camadas:
#   app    : /20 por AZ (EKS, EC2, Lambda e os VPC endpoints). Sai para a internet pelo NAT.
#   data   : /24 por AZ (RDS, ElastiCache). Aceita tráfego só da camada app e não tem rota de saída.
#   public : /24 por AZ, usada SOMENTE pelo NAT Gateway. Nenhuma carga roda nela.
# FinOps: um único NAT Gateway por VPC atende todas as zonas. Se a zona do NAT ficar indisponível,
# as outras zonas perdem a saída para a internet até ela voltar; só o que tiver VPC endpoint
# (S3 e DynamoDB por gateway e os endpoints de interface ligados) continua acessível.

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

locals {
  az_count = length(var.availability_zones)

  # 10.x.0.0/20, 10.x.16.0/20, 10.x.32.0/20
  app_cidrs = [for i in range(local.az_count) : cidrsubnet(var.cidr_block, 4, i)]
  # 10.x.48.0/24, 10.x.49.0/24, 10.x.50.0/24
  data_cidrs = [for i in range(local.az_count) : cidrsubnet(var.cidr_block, 8, 48 + i)]
  # 10.x.56.0/24, 10.x.57.0/24, 10.x.58.0/24
  public_cidrs = [for i in range(local.az_count) : cidrsubnet(var.cidr_block, 8, 56 + i)]

  nat_enabled = var.enable_nat_gateway
  tags        = merge(var.tags, { Environment = var.environment })
}

################################################################################
# VPC e proteções padrão
################################################################################

resource "aws_vpc" "this" {
  cidr_block           = var.cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.tags, { Name = "${var.name}-vpc" })
}

# O security group padrão fica sem nenhuma regra: nada usa ele por engano.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = "${var.name}-default-sg-sem-regras" })
}

# A NACL padrão nega tudo. Cada subnet usa a NACL da sua camada.
resource "aws_default_network_acl" "this" {
  default_network_acl_id = aws_vpc.this.default_network_acl_id
  tags                   = merge(local.tags, { Name = "${var.name}-default-nacl-nega-tudo" })
}

# A tabela de rotas principal fica sem rota extra; as subnets usam tabelas próprias.
resource "aws_default_route_table" "this" {
  default_route_table_id = aws_vpc.this.default_route_table_id
  tags                   = merge(local.tags, { Name = "${var.name}-rt-principal-sem-uso" })
}

################################################################################
# Subnets
################################################################################

resource "aws_subnet" "app" {
  count = local.az_count

  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.app_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  # app_subnet_tags vem por último para a stack acrescentar tags só nesta camada
  # (ex.: karpenter.sh/discovery, que o Karpenter usa para escolher as subnets).
  tags = merge(local.tags, {
    Name                              = "${var.name}-app-${var.availability_zones[count.index]}"
    Tier                              = "app"
    "kubernetes.io/role/internal-elb" = "1"
  }, var.app_subnet_tags)
}

resource "aws_subnet" "data" {
  count = local.az_count

  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.data_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  tags = merge(local.tags, {
    Name = "${var.name}-data-${var.availability_zones[count.index]}"
    Tier = "data"
  })
}

################################################################################
# Rotas
################################################################################

resource "aws_route_table" "app" {
  count  = local.az_count
  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = "${var.name}-rt-app-${var.availability_zones[count.index]}" })
}

resource "aws_route_table_association" "app" {
  count          = local.az_count
  subnet_id      = aws_subnet.app[count.index].id
  route_table_id = aws_route_table.app[count.index].id
}

# A camada data tem uma tabela só e nenhuma rota de saída: só fala dentro da VPC.
resource "aws_route_table" "data" {
  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = "${var.name}-rt-data" })
}

resource "aws_route_table_association" "data" {
  count          = local.az_count
  subnet_id      = aws_subnet.data[count.index].id
  route_table_id = aws_route_table.data.id
}

################################################################################
# Saída para a internet: subnet pública só para o NAT e um NAT Gateway único
################################################################################

resource "aws_subnet" "public" {
  count = local.nat_enabled ? local.az_count : 0

  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.public_cidrs[count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false

  # Sem a tag kubernetes.io/role/elb: nenhum load balancer público é criado aqui.
  tags = merge(local.tags, {
    Name = "${var.name}-public-nat-${var.availability_zones[count.index]}"
    Tier = "public-nat"
  })
}

resource "aws_internet_gateway" "this" {
  count = local.nat_enabled ? 1 : 0

  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = "${var.name}-igw" })
}

resource "aws_route_table" "public" {
  count = local.nat_enabled ? 1 : 0

  vpc_id = aws_vpc.this.id
  tags   = merge(local.tags, { Name = "${var.name}-rt-public-nat" })
}

resource "aws_route" "public_internet" {
  count = local.nat_enabled ? 1 : 0

  route_table_id         = aws_route_table.public[0].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this[0].id
}

resource "aws_route_table_association" "public" {
  count = local.nat_enabled ? local.az_count : 0

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public[0].id
}

resource "aws_eip" "nat" {
  count = local.nat_enabled ? 1 : 0

  domain = "vpc"
  tags   = merge(local.tags, { Name = "${var.name}-nat" })

  depends_on = [aws_internet_gateway.this]
}

# Um NAT Gateway para todas as zonas (FinOps). Fica na primeira zona.
resource "aws_nat_gateway" "this" {
  count = local.nat_enabled ? 1 : 0

  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.public[0].id
  tags          = merge(local.tags, { Name = "${var.name}-nat" })

  depends_on = [aws_internet_gateway.this]
}

# Todas as tabelas da camada app usam o mesmo NAT.
resource "aws_route" "app_default_via_nat" {
  count = local.nat_enabled ? local.az_count : 0

  route_table_id         = aws_route_table.app[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[0].id
}

resource "aws_vpc_peering_connection" "shared" {
  count = var.peering == null ? 0 : 1

  vpc_id        = aws_vpc.this.id
  peer_vpc_id   = var.peering.peer_vpc_id
  peer_owner_id = var.peering.peer_owner_id
  auto_accept   = false

  tags = merge(local.tags, { Name = "${var.name}-to-shared" })
}

resource "aws_route" "app_to_shared" {
  count = var.peering == null ? 0 : local.az_count

  route_table_id            = aws_route_table.app[count.index].id
  destination_cidr_block    = var.peering.peer_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.shared[0].id
}

################################################################################
# NACLs por camada
################################################################################

resource "aws_network_acl" "app" {
  vpc_id     = aws_vpc.this.id
  subnet_ids = aws_subnet.app[*].id
  tags       = merge(local.tags, { Name = "${var.name}-nacl-app" })
}

# Entrada na camada app: tudo de dentro da VPC.
resource "aws_network_acl_rule" "app_in_vpc" {
  network_acl_id = aws_network_acl.app.id
  rule_number    = 100
  egress         = false
  protocol       = "-1"
  rule_action    = "allow"
  cidr_block     = var.cidr_block
}

# Entrada vinda da rede compartilhada (peering), quando existir.
resource "aws_network_acl_rule" "app_in_shared" {
  count = var.peering == null ? 0 : 1

  network_acl_id = aws_network_acl.app.id
  rule_number    = 110
  egress         = false
  protocol       = "-1"
  rule_action    = "allow"
  cidr_block     = var.peering.peer_cidr
}

# Respostas TCP de conexões que a camada app abriu para a internet (via NAT).
resource "aws_network_acl_rule" "app_in_return" {
  count = local.nat_enabled ? 1 : 0

  network_acl_id = aws_network_acl.app.id
  rule_number    = 200
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  from_port      = 1024
  to_port        = 65535
}

resource "aws_network_acl_rule" "app_out_vpc" {
  network_acl_id = aws_network_acl.app.id
  rule_number    = 100
  egress         = true
  protocol       = "-1"
  rule_action    = "allow"
  cidr_block     = var.cidr_block
}

resource "aws_network_acl_rule" "app_out_shared" {
  count = var.peering == null ? 0 : 1

  network_acl_id = aws_network_acl.app.id
  rule_number    = 110
  egress         = true
  protocol       = "-1"
  rule_action    = "allow"
  cidr_block     = var.peering.peer_cidr
}

# Saída para a internet (via NAT) só nas portas permitidas (padrão: 443).
resource "aws_network_acl_rule" "app_out_internet" {
  for_each = local.nat_enabled ? { for i, p in var.egress_ports : tostring(p) => i } : {}

  network_acl_id = aws_network_acl.app.id
  rule_number    = 200 + each.value
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  from_port      = tonumber(each.key)
  to_port        = tonumber(each.key)
}

# NACL da subnet pública: só o necessário para o NAT encaminhar a saída da camada app.
resource "aws_network_acl" "public" {
  count = local.nat_enabled ? 1 : 0

  vpc_id     = aws_vpc.this.id
  subnet_ids = aws_subnet.public[*].id
  tags       = merge(local.tags, { Name = "${var.name}-nacl-public-nat" })
}

# Entrada: tráfego da camada app que vai sair pelo NAT.
resource "aws_network_acl_rule" "public_in_from_app" {
  count = local.nat_enabled ? local.az_count : 0

  network_acl_id = aws_network_acl.public[0].id
  rule_number    = 100 + count.index
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = local.app_cidrs[count.index]
  from_port      = 0
  to_port        = 65535
}

# Entrada: respostas da internet para as conexões abertas pelo NAT.
resource "aws_network_acl_rule" "public_in_return" {
  count = local.nat_enabled ? 1 : 0

  network_acl_id = aws_network_acl.public[0].id
  rule_number    = 200
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  from_port      = 1024
  to_port        = 65535
}

# Saída: para a internet nas portas permitidas.
resource "aws_network_acl_rule" "public_out_internet" {
  for_each = local.nat_enabled ? { for i, p in var.egress_ports : tostring(p) => i } : {}

  network_acl_id = aws_network_acl.public[0].id
  rule_number    = 100 + each.value
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
  from_port      = tonumber(each.key)
  to_port        = tonumber(each.key)
}

# Saída: respostas de volta para a camada app.
resource "aws_network_acl_rule" "public_out_to_app" {
  count = local.nat_enabled ? local.az_count : 0

  network_acl_id = aws_network_acl.public[0].id
  rule_number    = 200 + count.index
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = local.app_cidrs[count.index]
  from_port      = 1024
  to_port        = 65535
}

resource "aws_network_acl" "data" {
  vpc_id     = aws_vpc.this.id
  subnet_ids = aws_subnet.data[*].id
  tags       = merge(local.tags, { Name = "${var.name}-nacl-data" })
}

# Camada data: entra só da camada app e só nas portas de banco/cache.
resource "aws_network_acl_rule" "data_in_from_app" {
  for_each = { for pair in setproduct(range(local.az_count), var.data_ingress_ports) : "${pair[0]}-${pair[1]}" => pair }

  network_acl_id = aws_network_acl.data.id
  rule_number    = 100 + each.value[0] * 10 + index(var.data_ingress_ports, each.value[1])
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = local.app_cidrs[each.value[0]]
  from_port      = each.value[1]
  to_port        = each.value[1]
}

# Respostas da camada data de volta para a camada app.
resource "aws_network_acl_rule" "data_out_to_app" {
  count = local.az_count

  network_acl_id = aws_network_acl.data.id
  rule_number    = 100 + count.index
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = local.app_cidrs[count.index]
  from_port      = 1024
  to_port        = 65535
}

# Replicação e failover entre AZs dentro da camada data (ex.: Multi-AZ do RDS, réplicas do Valkey).
resource "aws_network_acl_rule" "data_in_from_data" {
  count = local.az_count

  network_acl_id = aws_network_acl.data.id
  rule_number    = 300 + count.index
  egress         = false
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = local.data_cidrs[count.index]
  from_port      = 0
  to_port        = 65535
}

resource "aws_network_acl_rule" "data_out_to_data" {
  count = local.az_count

  network_acl_id = aws_network_acl.data.id
  rule_number    = 300 + count.index
  egress         = true
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = local.data_cidrs[count.index]
  from_port      = 0
  to_port        = 65535
}

################################################################################
# VPC endpoints
################################################################################

data "aws_iam_policy_document" "endpoint" {
  statement {
    sid       = "SomenteIdentidadesDaOrganizacao"
    actions   = ["*"]
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    dynamic "condition" {
      for_each = var.organization_id != "" ? [1] : []
      content {
        test     = "StringEquals"
        variable = "aws:PrincipalOrgID"
        values   = [var.organization_id]
      }
    }

    # Sem organização informada, restringe à própria conta.
    dynamic "condition" {
      for_each = var.organization_id == "" ? [1] : []
      content {
        test     = "StringEquals"
        variable = "aws:PrincipalAccount"
        values   = [data.aws_caller_identity.current.account_id]
      }
    }
  }
}

# Endpoints de gateway só alcançam recursos da própria conta ou da organização,
# o que impede copiar dados para buckets e tabelas de terceiros pela VPC.
# Exceções: buckets da AWS usados pelo ECR (camadas das imagens) e pelos repositórios do Amazon Linux.
data "aws_iam_policy_document" "gateway" {
  for_each = toset(["s3", "dynamodb"])

  statement {
    sid       = "RecursosDaContaOuOrganizacao"
    actions   = ["${each.key}:*"]
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = var.organization_id != "" ? "aws:ResourceOrgID" : "aws:ResourceAccount"
      values   = [var.organization_id != "" ? var.organization_id : data.aws_caller_identity.current.account_id]
    }
  }

  dynamic "statement" {
    for_each = each.key == "s3" ? [1] : []
    content {
      sid     = "BucketsDaAwsParaEcrEPacotes"
      actions = ["s3:GetObject"]
      resources = [
        "arn:aws:s3:::prod-${data.aws_region.current.name}-starport-layer-bucket/*",
        "arn:aws:s3:::al2023-repos-${data.aws_region.current.name}-*/*",
        "arn:aws:s3:::amazonlinux-2-repos-${data.aws_region.current.name}/*",
        "arn:aws:s3:::aws-ssm-${data.aws_region.current.name}/*",
        "arn:aws:s3:::amazon-ssm-${data.aws_region.current.name}/*",
        "arn:aws:s3:::aws-ssm-document-attachments-${data.aws_region.current.name}/*",
      ]

      principals {
        type        = "*"
        identifiers = ["*"]
      }
    }
  }
}

data "aws_iam_policy_document" "endpoint_sts" {
  source_policy_documents = [data.aws_iam_policy_document.endpoint.json]

  statement {
    sid       = "IrsaPorWebIdentitySoParaRolesDaConta"
    actions   = ["sts:AssumeRoleWithWebIdentity"]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

resource "aws_vpc_endpoint" "gateway" {
  for_each = toset(["s3", "dynamodb"])

  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${data.aws_region.current.name}.${each.key}"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = concat(aws_route_table.app[*].id, [aws_route_table.data.id])
  policy            = data.aws_iam_policy_document.gateway[each.key].json

  tags = merge(local.tags, { Name = "${var.name}-vpce-${each.key}" })
}

resource "aws_security_group" "endpoints" {
  name        = "${var.name}-vpc-endpoints"
  description = "HTTPS da VPC para os VPC endpoints de interface"
  vpc_id      = aws_vpc.this.id
  tags        = merge(local.tags, { Name = "${var.name}-vpc-endpoints" })
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https" {
  security_group_id = aws_security_group.endpoints.id
  description       = "HTTPS de dentro da VPC"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = var.cidr_block
}

resource "aws_vpc_endpoint" "interface" {
  for_each = toset(var.interface_endpoints)

  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${data.aws_region.current.name}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = slice(aws_subnet.app[*].id, 0, min(var.endpoint_az_count, local.az_count))
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true
  # O endpoint STS recebe uma policy própria: AssumeRoleWithWebIdentity (IRSA dos pods) é uma
  # chamada sem identidade AWS assinada e seria negada pela condição de organização.
  policy = each.key == "sts" ? data.aws_iam_policy_document.endpoint_sts.json : data.aws_iam_policy_document.endpoint.json

  tags = merge(local.tags, { Name = "${var.name}-vpce-${replace(each.key, ".", "-")}" })
}

