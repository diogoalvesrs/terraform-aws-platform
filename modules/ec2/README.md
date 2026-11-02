# ec2

Cria uma instância EC2 com security group próprio, volumes EBS criptografados e IMDSv2 obrigatório.

## O que faz

- Instância EC2 com volume raiz e volumes adicionais configuráveis, criptografados por padrão (chave KMS opcional).
- IMDSv2 obrigatório (`http_tokens = required`) com hop limit configurável.
- Security group `<name>-sg` com regras de entrada e saída parametrizadas, mais security groups extras opcionais.
- `ignore_changes` em `ami`, `user_data` e `associate_public_ip_address`: uma AMI nova não recria a instância, mudança de user data é feita num apply dedicado e EIP associada não gera diff falso.
- Tags `Environment`, `ManagedBy` e `Name`, mais as tags recebidas em `tags` (por exemplo, a saída do módulo `finops-tags`).

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `name` | string | (obrigatório) | Nome da instância e base do nome do SG. |
| `environment` | string | (obrigatório) | Ambiente. |
| `ami_id` | string | (obrigatório) | AMI. |
| `subnet_id` | string | (obrigatório) | Subnet. |
| `vpc_id` | string | (obrigatório) | VPC do security group. |
| `instance_type` | string | `t3a.medium` | Tipo da instância. |
| `associate_public_ip_address` | bool | `false` | IP público. |
| `source_dest_check` | bool | `true` | Verificação de origem/destino. |
| `user_data` | string | `null` | Conteúdo do user data. |
| `iam_instance_profile` | string | `null` | Instance profile. |
| `key_name` | string | `null` | Key pair (prefira SSM). |
| `root_volume_size` | number | `20` | GiB do volume raiz. |
| `root_volume_type` | string | `gp3` | Tipo do volume raiz. |
| `root_volume_delete_on_termination` | bool | `true` | Apaga o volume raiz ao terminar. |
| `root_volume_encrypted` | bool | `true` | Criptografa o volume raiz. |
| `root_volume_iops` | number | `null` | IOPS do volume raiz. |
| `kms_key_id` | string | `null` | Chave KMS dos volumes. |
| `ebs_block_devices` | list(object) | `[]` | Volumes adicionais. |
| `ingress_rules` | list(object) | `[]` | Regras de entrada. |
| `egress_rules` | list(object) | saída liberada | Regras de saída. |
| `additional_security_group_ids` | list(string) | `[]` | SGs extras. |
| `instance_name_tag_override` | string | `null` | Sobrescreve só a tag Name. |
| `metadata_hop_limit` | number | `1` | Hop limit do IMDSv2. |
| `tags` | map(string) | `{}` | Tags adicionais. |

## Saídas

| Nome | Descrição |
|------|-----------|
| `instance_id`, `instance_arn` | Identificação da instância. |
| `instance_private_ip`, `instance_public_ip` | IPs. |
| `instance_private_dns`, `instance_public_dns` | DNS. |
| `primary_network_interface_id` | ENI primária. |
| `security_group_id`, `security_group_name` | Security group criado. |

## Exemplo de uso

```hcl
module "payments_worker" {
  source = "../../modules/ec2"

  name                 = "acme-homologacao-payments-worker"
  environment          = "homologacao"
  ami_id               = "ami-0a1b2c3d4e5f67890"
  subnet_id            = "subnet-0a1b2c3d4e5f67890"
  vpc_id               = "vpc-0a1b2c3d4e5f67890"
  iam_instance_profile = "acme-homologacao-ec2-ssm"

  ingress_rules = [
    {
      from_port   = 8080
      to_port     = 8080
      protocol    = "tcp"
      cidr_blocks = ["10.20.0.0/16"]
      description = "HTTP interno"
    }
  ]
}
```

Exemplo completo (volume extra, user data e tags do `finops-tags`) em `examples/basic`.
