variable "name" {
  type        = string
  description = "Nome da instância EC2 (também define o nome do security group <name>-sg)."
}

variable "environment" {
  type        = string
  description = "Nome do ambiente (ex.: producao, homologacao). Vai para a tag Environment."
}

variable "ami_id" {
  type        = string
  description = "ID da AMI da instância."
}

variable "instance_type" {
  type        = string
  description = "Tipo da instância."
  default     = "t3a.medium"
}

variable "subnet_id" {
  type        = string
  description = "Subnet onde a instância sobe."
}

variable "vpc_id" {
  type        = string
  description = "VPC onde o security group é criado."
}

variable "associate_public_ip_address" {
  type        = bool
  description = "Associa IP público à instância."
  default     = false
}

variable "source_dest_check" {
  type        = bool
  description = "Verificação de origem/destino (false para instâncias que roteiam tráfego, como NAT)."
  default     = true
}

variable "user_data" {
  type        = string
  description = "Conteúdo do user data (use file() ou templatefile() no chamador)."
  default     = null
}

variable "iam_instance_profile" {
  type        = string
  description = "Instance profile IAM da instância."
  default     = null
}

variable "key_name" {
  type        = string
  description = "Key pair para SSH. Prefira acesso via SSM Session Manager e deixe null."
  default     = null
}

variable "root_volume_size" {
  type        = number
  description = "Tamanho do volume raiz em GiB."
  default     = 20
}

variable "root_volume_type" {
  type        = string
  description = "Tipo do volume raiz: standard, gp2, gp3, io1, io2, sc1 ou st1."
  default     = "gp3"

  validation {
    condition     = contains(["standard", "gp2", "gp3", "io1", "io2", "sc1", "st1"], var.root_volume_type)
    error_message = "root_volume_type inválido."
  }
}

variable "root_volume_delete_on_termination" {
  type        = bool
  description = "Apaga o volume raiz quando a instância é terminada."
  default     = true
}

variable "root_volume_encrypted" {
  type        = bool
  description = "Criptografa o volume raiz."
  default     = true
}

variable "root_volume_iops" {
  type        = number
  description = "IOPS provisionados do volume raiz."
  default     = null
}

variable "kms_key_id" {
  type        = string
  description = "(Opcional) ARN da chave KMS dos volumes criptografados. Null usa a chave padrão aws/ebs."
  default     = null
}

variable "ebs_block_devices" {
  type = list(object({
    device_name           = string
    volume_size           = number
    volume_type           = optional(string, "gp3")
    delete_on_termination = optional(bool, true)
    encrypted             = optional(bool, true)
    iops                  = optional(number)
    snapshot_id           = optional(string)
  }))
  description = "Volumes EBS adicionais anexados à instância."
  default     = []
}

variable "ingress_rules" {
  type = list(object({
    from_port       = number
    to_port         = number
    protocol        = string
    cidr_blocks     = optional(list(string), [])
    security_groups = optional(list(string), [])
    description     = string
  }))
  description = "Regras de entrada do security group."
  default     = []
}

variable "egress_rules" {
  type = list(object({
    from_port   = number
    to_port     = number
    protocol    = string
    cidr_blocks = list(string)
    description = string
  }))
  description = "Regras de saída do security group."
  default = [
    {
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
      description = "Allow all outbound traffic"
    }
  ]
}

variable "tags" {
  type        = map(string)
  description = "Tags adicionais (ex.: saída do módulo finops-tags)."
  default     = {}
}

variable "instance_name_tag_override" {
  type        = string
  description = "Sobrescreve só a tag Name da instância e dos volumes, sem mudar var.name (que define o nome do security group)."
  default     = null
}

variable "additional_security_group_ids" {
  type        = list(string)
  description = "Security groups extras anexados além do criado pelo módulo."
  default     = []
}

variable "metadata_hop_limit" {
  type        = number
  description = "http_put_response_hop_limit do IMDSv2 (2 quando containers na instância precisam do IMDS)."
  default     = 1

  validation {
    condition     = var.metadata_hop_limit >= 1 && var.metadata_hop_limit <= 64
    error_message = "metadata_hop_limit deve estar entre 1 e 64."
  }
}
