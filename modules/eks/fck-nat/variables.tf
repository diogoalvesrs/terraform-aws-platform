variable "name" {
  type        = string
  description = "Nome usado nos recursos do fck-nat."

  validation {
    condition     = length(trimspace(var.name)) > 0
    error_message = "name não pode ser vazio."
  }
}

variable "vpc_id" {
  type        = string
  description = "VPC onde o security group do fck-nat é criado."
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR primário da VPC, liberado para sair pelo fck-nat."

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr precisa ser um CIDR válido."
  }
}

variable "public_subnet_id" {
  type        = string
  description = "Subnet pública onde a instância do fck-nat sobe."
}

variable "private_route_table_ids" {
  type        = list(string)
  description = "Route tables privadas que recebem a rota default via fck-nat. Vazio para gerenciar as rotas fora do módulo."
  default     = []
}

variable "instance_type" {
  type        = string
  description = "Tipo da instância do fck-nat (família ARM, como t4g, combinando com a AMI arm64)."
  default     = "t4g.nano"
}

variable "iam_instance_profile" {
  type        = string
  description = "Instance profile IAM opcional (ex.: para acesso via SSM)."
  default     = null
}

variable "existing_eip_allocation_id" {
  type        = string
  description = "Allocation ID de um Elastic IP existente a associar. Null cria um EIP novo."
  default     = null
}

variable "ami_owners" {
  type        = list(string)
  description = "Contas AWS donas da AMI do fck-nat. Use a conta publicadora indicada na documentação oficial do projeto fck-nat (ou a sua própria, se fizer o build da AMI)."

  validation {
    condition     = length(var.ami_owners) > 0 && alltrue([for o in var.ami_owners : can(regex("^([0-9]{12}|self|amazon)$", o))])
    error_message = "ami_owners precisa ter ao menos um ID de conta de 12 dígitos, self ou amazon."
  }
}

variable "ami_name_filter" {
  type        = string
  description = "Filtro de nome da AMI do fck-nat."
  default     = "fck-nat-al2023-*-arm64-ebs"
}

variable "ami_architecture" {
  type        = string
  description = "Arquitetura da AMI (arm64 ou x86_64). Precisa combinar com instance_type e ami_name_filter."
  default     = "arm64"

  validation {
    condition     = contains(["arm64", "x86_64"], var.ami_architecture)
    error_message = "ami_architecture deve ser arm64 ou x86_64."
  }
}

variable "tags" {
  type        = map(string)
  description = "Tags aplicadas a todos os recursos."
  default     = {}
}
