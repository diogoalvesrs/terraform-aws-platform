locals {
  name = "acme-${var.environment}"

  # /24 por subnet: públicas a partir de .0, privadas a partir de .10
  public_subnets  = { for i, az in var.availability_zones : az => cidrsubnet(var.vpc_cidr, 8, i) }
  private_subnets = { for i, az in var.availability_zones : az => cidrsubnet(var.vpc_cidr, 8, i + 10) }

  nat_azs = var.single_nat_gateway ? [var.availability_zones[0]] : var.availability_zones
}

################################################################################
# VPC
################################################################################

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name}-vpc"
  }
}

# Hardening: o security group padrão da VPC fica sem nenhuma regra, assim
# nada usa ele por acidente.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${local.name}-default-sg-sem-regras"
  }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${local.name}-igw"
  }
}

################################################################################
# Subnets
################################################################################

resource "aws_subnet" "public" {
  for_each = local.public_subnets

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = each.value
  map_public_ip_on_launch = false

  tags = {
    Name                     = "${local.name}-public-${each.key}"
    Tier                     = "public"
    "kubernetes.io/role/elb" = "1"
  }
}

resource "aws_subnet" "private" {
  for_each = local.private_subnets

  vpc_id            = aws_vpc.this.id
  availability_zone = each.key
  cidr_block        = each.value

  tags = {
    Name                              = "${local.name}-private-${each.key}"
    Tier                              = "private"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

################################################################################
# NAT Gateway
################################################################################

resource "aws_eip" "nat" {
  for_each = toset(local.nat_azs)

  domain = "vpc"

  tags = {
    Name = "${local.name}-nat-${each.key}"
  }
}

resource "aws_nat_gateway" "this" {
  for_each = toset(local.nat_azs)

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id

  tags = {
    Name = "${local.name}-nat-${each.key}"
  }

  depends_on = [aws_internet_gateway.this]
}

################################################################################
# Rotas
################################################################################

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${local.name}-public-rt"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# Uma tabela privada por zona: com um NAT por zona, o tráfego não cruza
# zonas; com NAT único, todas apontam para o mesmo.
resource "aws_route_table" "private" {
  for_each = aws_subnet.private

  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${local.name}-private-rt-${each.key}"
  }
}

resource "aws_route" "private_nat" {
  for_each = aws_route_table.private

  route_table_id         = each.value.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[var.single_nat_gateway ? local.nat_azs[0] : each.key].id
}

resource "aws_route_table_association" "private" {
  for_each = aws_subnet.private

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private[each.key].id
}

################################################################################
# VPC peering com a rede compartilhada (10.0.0.0/16)
################################################################################

# A conexão é criada aqui (lado solicitante). O aceite e as rotas de volta
# ficam no código da conta dona da rede compartilhada.
resource "aws_vpc_peering_connection" "shared" {
  vpc_id        = aws_vpc.this.id
  peer_vpc_id   = var.shared_vpc_id
  peer_owner_id = var.shared_vpc_owner_id
  peer_region   = "sa-east-1"

  tags = {
    Name = "${local.name}-to-shared-network"
    Side = "requester"
  }
}

resource "aws_route" "public_to_shared" {
  route_table_id            = aws_route_table.public.id
  destination_cidr_block    = var.shared_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.shared.id
}

resource "aws_route" "private_to_shared" {
  for_each = aws_route_table.private

  route_table_id            = each.value.id
  destination_cidr_block    = var.shared_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.shared.id
}

################################################################################
# Security group de exemplo (orders-api)
################################################################################

resource "aws_security_group" "orders_api" {
  name        = "${local.name}-orders-api"
  description = "Trafego da aplicacao orders-api"
  vpc_id      = aws_vpc.this.id

  tags = {
    Name    = "${local.name}-orders-api"
    Service = "orders-api"
  }
}

# Entrada só de dentro da VPC (load balancer) e da rede compartilhada (VPN e ferramentas).
resource "aws_vpc_security_group_ingress_rule" "orders_api_from_vpc" {
  security_group_id = aws_security_group.orders_api.id
  description       = "HTTP da aplicacao a partir da VPC"
  ip_protocol       = "tcp"
  from_port         = 8080
  to_port           = 8080
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_vpc_security_group_ingress_rule" "orders_api_from_shared" {
  security_group_id = aws_security_group.orders_api.id
  description       = "HTTP da aplicacao a partir da rede compartilhada"
  ip_protocol       = "tcp"
  from_port         = 8080
  to_port           = 8080
  cidr_ipv4         = var.shared_vpc_cidr
}

resource "aws_vpc_security_group_egress_rule" "orders_api_all" {
  security_group_id = aws_security_group.orders_api.id
  description       = "Saida liberada (passa pelo NAT)"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
