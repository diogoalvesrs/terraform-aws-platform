# Módulo vpc

VPC com as cargas só em subnets privadas e saída para a internet por um NAT Gateway único, pensada para segurança e custo baixo.

## O que cria

- **VPC** `/16` com DNS habilitado.
- **Três camadas de subnets** por zona:
  - `app` (`/20`): EKS, EC2, Lambda e VPC endpoints. Sai para a internet pelo NAT.
  - `data` (`/24`): RDS e ElastiCache. Recebe tráfego só da camada `app`, nas portas de banco e cache (NACL), e não tem rota de saída.
  - `public` (`/24`): usada **somente** pelo NAT Gateway. Nenhuma carga ou load balancer roda nela, e ela não tem a tag de ELB do Kubernetes.
- **Saída para a internet:** Internet Gateway, um Elastic IP e **um NAT Gateway único** na primeira zona, compartilhado por todas as zonas da camada `app`. O IP de saída é fixo (`nat_public_ip`), o que facilita liberar a plataforma em parceiros e serve de perímetro de rede em policies (`aws:SourceIp`).
- **Nada exposto:** nenhum IP público automático (`map_public_ip_on_launch = false`). NACLs por camada: a pública só encaminha a saída da camada `app` e as respostas, e a `app` só sai nas portas de `egress_ports` (padrão 443).
- **Proteções padrão:** security group padrão sem regras, NACL padrão negando tudo, tabela de rotas principal sem uso.
- **VPC endpoints:**
  - gateway para S3 e DynamoDB (gratuitos e sempre ligados), com policy que só alcança recursos da própria conta ou da organização, mais os buckets da AWS usados pelo ECR, pelo SSM e pelos repositórios do Amazon Linux;
  - interface só quando pedidos em `interface_endpoints` (padrão: nenhum, tudo sai pelo NAT), com policy que aceita apenas identidades da conta ou da organização. Se o endpoint STS for ligado, a policy dele também libera `AssumeRoleWithWebIdentity` para as roles da conta (IRSA dos pods).
- **Peering opcional** com a rede compartilhada (o aceite é feito na conta dona).
- **Flow logs** em S3 (Parquet, partição por hora), com bloqueio de acesso público, TLS obrigatório e retenção configurável (`flow_logs_retention_days`).

## FinOps

| Item | Custo | Escolha do módulo |
|---|---|---|
| NAT Gateway | cobrança por hora e por GB processado | **um único NAT** para todas as zonas, em vez de um por zona |
| Endpoint de gateway (S3, DynamoDB) | gratuito | sempre ligado; tira esse tráfego do NAT (menos GB pago) |
| Endpoint de interface | por hora, por zona e por GB | **nenhum por padrão**; ligue só o que justificar o custo (ex.: `ecr.api`, `ecr.dkr` e `sts` em produção) e escolha as zonas com `endpoint_az_count` |
| Flow logs | CloudWatch cobra por GB ingerido | S3 em Parquet, `max_aggregation_interval = 600`, ciclo de vida Standard-IA (30 dias) e Glacier IR (90) só quando a retenção passa desses dias, e exclusão na retenção |
| Criptografia dos logs | KMS cobra por requisição | SSE-S3 (AES256), sem custo de requisição |
| Volume de logs | proporcional ao tráfego | `flow_logs_traffic_type = "REJECT"` e retenção curta em homologação |

**Troca consciente:** com um NAT só, se a zona dele ficar indisponível, as outras zonas perdem a saída para a internet até a zona voltar. Continuam acessíveis só os serviços com VPC endpoint: S3 e DynamoDB (gateway) e os endpoints de interface que estiverem ligados. Por isso, em produção, vale ligar `ecr.api`, `ecr.dkr` e `sts` em 2 zonas: os nós seguem baixando imagens e os pods seguem obtendo credenciais IRSA.

## Entradas principais

| Nome | Descrição | Padrão |
|---|---|---|
| `name` | Prefixo dos nomes (ex.: `acme-producao`) | obrigatório |
| `environment` | `producao` ou `homologacao` | obrigatório |
| `cidr_block` | CIDR `/16` da VPC | obrigatório |
| `availability_zones` | 2 ou 3 zonas | obrigatório |
| `enable_nat_gateway` | Cria subnet pública, Internet Gateway e o NAT único | `true` |
| `egress_ports` | Portas TCP de saída da camada app pelo NAT | `[443]` |
| `interface_endpoints` | Serviços com endpoint de interface | `[]` (nenhum) |
| `endpoint_az_count` | Zonas dos endpoints de interface | `2` |
| `data_ingress_ports` | Portas da camada data liberadas para a camada app | `[3306, 5432, 6379]` |
| `peering` | Peering com a rede compartilhada | `null` |
| `organization_id` | Restringe os endpoints à organização | `""` (restringe à conta) |
| `flow_logs_destination` | `s3` ou `cloud-watch-logs` | `s3` |
| `flow_logs_traffic_type` | `ALL`, `ACCEPT` ou `REJECT` | `ALL` |
| `flow_logs_retention_days` | Retenção em dias (mínimo 1) | `90` |
| `app_subnet_tags` | Tags extras só nas subnets da camada app (ex.: `karpenter.sh/discovery`) | `{}` |

## Saídas principais

`vpc_id`, `vpc_cidr`, `app_subnet_ids`, `app_subnet_cidrs`, `data_subnet_ids`, `data_subnet_cidrs`, `public_subnet_ids`, `private_subnet_ids` (alias da camada app), `nat_public_ip`, `app_route_table_ids`, `data_route_table_id`, `endpoints_security_group_id`, `interface_endpoint_ids`, `gateway_endpoint_ids`, `all_endpoint_ids`, `flow_logs_destination_arn`, `peering_connection_id`.

## Exemplo

```hcl
module "vpc" {
  source = "../../../../modules/vpc"

  name               = "acme-homologacao"
  environment        = "homologacao"
  cidr_block         = "10.20.0.0/16"
  availability_zones = ["sa-east-1a", "sa-east-1b"]

  # Sem endpoints de interface: tudo sai pelo NAT único.
  flow_logs_traffic_type   = "REJECT"
  flow_logs_retention_days = 30
}
```
