# eks/fck-nat

Cria uma instância [fck-nat](https://fck-nat.dev) para a saída de internet das subnets privadas de uma VPC, como alternativa de baixo custo ao NAT Gateway (ambientes não produtivos ou de tráfego baixo).

## O que faz

- Instância EC2 com a AMI do fck-nat (AL2023, ARM64 por padrão), `source_dest_check = false`, IMDSv2 obrigatório e volume raiz criptografado.
- Security group que libera entrada a partir do CIDR da VPC e toda a saída.
- Elastic IP novo ou associação de um EIP existente (IP de saída estável).
- Rotas default (`0.0.0.0/0`) opcionais nas route tables privadas, apontando para a ENI da instância.
- `ignore_changes` em `ami`: uma AMI nova não recria o NAT.

Ponto de atenção: é uma única instância (ponto único de falha). Para produção, prefira NAT Gateway por AZ ou várias instâncias fck-nat.

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `name` | string | (obrigatório) | Nome dos recursos. |
| `vpc_id` | string | (obrigatório) | VPC. |
| `vpc_cidr` | string | (obrigatório) | CIDR liberado para sair pelo NAT. |
| `public_subnet_id` | string | (obrigatório) | Subnet pública da instância. |
| `ami_owners` | list(string) | (obrigatório) | Conta publicadora da AMI do fck-nat. |
| `private_route_table_ids` | list(string) | `[]` | Route tables que recebem a rota default. |
| `instance_type` | string | `t4g.nano` | Tipo da instância (ARM). |
| `iam_instance_profile` | string | `null` | Instance profile (ex.: SSM). |
| `existing_eip_allocation_id` | string | `null` | EIP existente. |
| `ami_name_filter` | string | `fck-nat-al2023-*-arm64-ebs` | Filtro de nome da AMI. |
| `ami_architecture` | string | `arm64` | Arquitetura da AMI. |
| `tags` | map(string) | `{}` | Tags. |

Se as route tables já tiverem rota default (por exemplo, para um NAT Gateway), deixe `private_route_table_ids = []` até a janela de troca.

## Saídas

| Nome | Descrição |
|------|-----------|
| `ami_id` | AMI usada. |
| `instance_id`, `instance_arn` | Instância. |
| `network_interface_id` | ENI alvo das rotas. |
| `security_group_id` | Security group. |
| `eip_allocation_id`, `eip_public_ip` | Elastic IP de saída. |
| `route_ids` | Rotas criadas. |

## Exemplo de uso

```hcl
module "fck_nat" {
  source = "../../modules/eks/fck-nat"

  name                    = "acme-homologacao-fck-nat"
  vpc_id                  = module.vpc.vpc_id
  vpc_cidr                = "10.20.0.0/16"
  public_subnet_id        = module.vpc.public_subnets[0]
  private_route_table_ids = module.vpc.private_route_table_ids
  ami_owners              = [var.fck_nat_ami_owner]
}
```

Exemplo completo em `examples/basic`.
