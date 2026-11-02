variable "name" {
  description = "Prefixo dos nomes dos recursos (ex.: acme-producao)."
  type        = string
}

variable "environment" {
  description = "Ambiente (producao ou homologacao). Vai para as tags."
  type        = string

  validation {
    condition     = contains(["producao", "homologacao"], var.environment)
    error_message = "Use producao ou homologacao."
  }
}

variable "cidr_block" {
  description = "CIDR da VPC. Precisa ser /16 para o plano de subnets do módulo."
  type        = string

  validation {
    condition     = can(cidrhost(var.cidr_block, 0)) && endswith(var.cidr_block, "/16")
    error_message = "Informe um CIDR /16 válido (ex.: 10.10.0.0/16)."
  }
}

variable "availability_zones" {
  description = "Zonas de disponibilidade. Use pelo menos 2."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2 && length(var.availability_zones) <= 3
    error_message = "Informe 2 ou 3 zonas de disponibilidade."
  }
}

variable "data_ingress_ports" {
  description = "Portas que a camada app pode acessar na camada data (NACL). Padrão: MySQL, PostgreSQL e Redis/Valkey."
  type        = list(number)
  default     = [3306, 5432, 6379]
}

variable "interface_endpoints" {
  description = <<-EOT
    Serviços com VPC endpoint de interface (nome curto, ex.: ecr.api). Cada endpoint é cobrado por hora, por zona
    e por GB, então o padrão é nenhum: o tráfego para a AWS sai pelo NAT. Ligue só o que justificar o custo
    (ex.: ecr.api, ecr.dkr e sts em produção, para o EKS seguir baixando imagens e obtendo credenciais IRSA
    se a zona do NAT cair). S3 e DynamoDB usam endpoint de gateway, que é gratuito, e estão sempre ligados.
  EOT
  type        = list(string)
  default     = []
}

variable "endpoint_az_count" {
  description = "Em quantas zonas criar os endpoints de interface. 1 reduz o custo (bom para homologação); 2 ou mais dá alta disponibilidade."
  type        = number
  default     = 2

  validation {
    condition     = var.endpoint_az_count >= 1 && var.endpoint_az_count <= 3
    error_message = "Use de 1 a 3 zonas."
  }
}

variable "organization_id" {
  description = "ID da AWS Organization. Quando informado, as policies dos endpoints só aceitam identidades da organização."
  type        = string
  default     = ""
}

variable "enable_nat_gateway" {
  description = "Cria a subnet pública (só para o NAT), o Internet Gateway e um NAT Gateway único que atende todas as zonas da camada app. false: a VPC fica sem saída para a internet."
  type        = bool
  default     = true
}

variable "egress_ports" {
  description = "Portas TCP que a camada app pode usar para sair para a internet pelo NAT (NACL)."
  type        = list(number)
  default     = [443]

  validation {
    condition     = length(var.egress_ports) > 0 && length(var.egress_ports) <= 10
    error_message = "Informe de 1 a 10 portas."
  }
}

variable "peering" {
  description = "Peering opcional com a rede compartilhada (o aceite é feito na conta dona)."
  type = object({
    peer_vpc_id   = string
    peer_owner_id = string
    peer_cidr     = string
  })
  default = null
}

variable "flow_logs_destination" {
  description = "Destino dos flow logs: s3 (padrão, mais barato) ou cloud-watch-logs (mais caro, para alertas em tempo real)."
  type        = string
  default     = "s3"

  validation {
    condition     = contains(["s3", "cloud-watch-logs"], var.flow_logs_destination)
    error_message = "Use s3 ou cloud-watch-logs."
  }
}

variable "flow_logs_traffic_type" {
  description = "Tráfego registrado: ALL, ACCEPT ou REJECT. REJECT reduz muito o volume e mantém o que interessa para segurança."
  type        = string
  default     = "ALL"

  validation {
    condition     = contains(["ALL", "ACCEPT", "REJECT"], var.flow_logs_traffic_type)
    error_message = "Use ALL, ACCEPT ou REJECT."
  }
}

variable "flow_logs_retention_days" {
  description = "Dias de retenção dos flow logs. No S3, as transições de classe só entram quando a retenção passa do dia da transição (30 para Standard-IA, 90 para Glacier IR). No CloudWatch Logs, use um valor aceito pelo serviço (ex.: 7, 30, 90, 365)."
  type        = number
  default     = 90

  validation {
    condition     = var.flow_logs_retention_days >= 1
    error_message = "Informe pelo menos 1 dia de retenção."
  }
}

variable "tags" {
  description = "Tags adicionais (as padrão vêm do default_tags do provider)."
  type        = map(string)
  default     = {}
}

variable "app_subnet_tags" {
  description = "Tags extras só nas subnets da camada app (ex.: karpenter.sh/discovery = nome do cluster EKS)."
  type        = map(string)
  default     = {}
}
