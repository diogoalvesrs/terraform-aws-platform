variable "environment" {
  description = "Nome do ambiente."
  type        = string
  default     = "producao"
}

variable "vpc_cidr" {
  description = "CIDR da VPC do ambiente."
  type        = string
  default     = "10.10.0.0/16"
}

variable "availability_zones" {
  description = "Zonas usadas pelas subnets."
  type        = list(string)
  default     = ["sa-east-1a", "sa-east-1b", "sa-east-1c"]
}

variable "endpoint_az_count" {
  description = "Zonas com os endpoints de interface ECR e STS (custo por zona). 2 mantém o pull de imagens e o IRSA se uma zona cair."
  type        = number
  default     = 2
}

variable "flow_logs_traffic_type" {
  description = "Tráfego registrado nos flow logs."
  type        = string
  default     = "ALL"
}

variable "flow_logs_retention_days" {
  description = "Dias de retenção dos flow logs no S3."
  type        = number
  default     = 365
}

variable "organization_id" {
  description = "ID da organização (saída de management/organizations) para restringir os endpoints."
  type        = string
  default     = "o-exampleorgid"
}

variable "shared_vpc_id" {
  description = "VPC da rede compartilhada (fictícia)."
  type        = string
  default     = "vpc-0a1b2c3d4e5f67890"
}

variable "shared_vpc_owner_id" {
  description = "Conta dona da rede compartilhada."
  type        = string
  default     = "000000000000"
}

variable "shared_vpc_cidr" {
  description = "CIDR da rede compartilhada."
  type        = string
  default     = "10.0.0.0/16"
}

variable "internal_zone_name" {
  description = "Zona DNS privada do ambiente."
  type        = string
  default     = "internal.example.com"
}

variable "eks_cluster_name" {
  description = "Cluster EKS do ambiente (stack eks). Vai na tag karpenter.sh/discovery das subnets app."
  type        = string
  default     = "acme-producao-eks"
}
