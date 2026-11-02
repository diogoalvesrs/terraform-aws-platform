# elasticache-redis

Cria um cluster Redis no Amazon ElastiCache com security group próprio e alarmes do CloudWatch ligados automaticamente em produção.

## O que faz

- Cluster `aws_elasticache_cluster` (engine Redis) com tipo de nó, versão, parameter group e porta configuráveis.
- Security group liberando a porta do Redis para `allowed_cidr_blocks`, mais regras extras com descrição própria.
- Snapshots automáticos e janela de manutenção opcionais.
- Três alarmes (CPU, uso de memória e conexões), criados quando:
  - `cloudwatch_alarm_enabled = true`, ou o ambiente é de produção (`prod`, `producao`, `production`) e a variável está null;
  - `enable_cloudwatch_alarms = true`;
  - `sns_topic_arn` foi informado.
- Tags padrão via módulo `finops-tags`.

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `redis_name` | string | (obrigatório) | Nome do cluster. |
| `redis_subnet_group` | string | (obrigatório) | Subnet group do ElastiCache. |
| `vpc_id` | string | (obrigatório) | VPC do security group. |
| `allowed_cidr_blocks` | list(string) | (obrigatório) | CIDRs com acesso. |
| `environment` | string | (obrigatório) | Ambiente. |
| `redis_node_type` | string | `cache.t4g.micro` | Tipo de nó. |
| `num_cache_nodes` | number | `1` | Quantidade de nós. |
| `redis_parameter_group_name` | string | `default.redis7` | Parameter group. |
| `redis_engine_version` | string | `7.1` | Versão do Redis. |
| `redis_port` | number | `6379` | Porta. |
| `additional_ingress_rules` | list(object) | `[]` | Regras extras. |
| `snapshot_retention_limit` | number | `0` | Dias de snapshot. |
| `maintenance_window` | string | `null` | Janela de manutenção. |
| `enable_cloudwatch_alarms` | bool | `true` | Chave geral dos alarmes. |
| `cloudwatch_alarm_enabled` | bool | `null` | Força ligar ou desligar. |
| `sns_topic_arn` | string | `""` | Destino dos alarmes. |
| `cpu_threshold` | number | `80` | Limite de CPU (%). |
| `memory_usage_threshold` | number | `90` | Limite de memória (%). |
| `current_connections_threshold` | number | `50` | Limite de conexões. |
| `finops_owner`, `finops_env`, `finops_service`, `finops_workload`, `finops_cost_center` | string | `""` | Repassadas ao módulo `finops-tags`. |
| `tags` | map(string) | `{}` | Tags adicionais. |

## Saídas

| Nome | Descrição |
|------|-----------|
| `redis_endpoint` | Endereço do nó. |
| `redis_port` | Porta. |
| `redis_security_group_id` | Security group. |
| `redis_cluster_id` | ID do cluster. |
| `alarm_arns` | ARNs dos alarmes criados. |

## Exemplo de uso

```hcl
module "orders_cache" {
  source = "../../modules/elasticache-redis"

  redis_name          = "acme-homologacao-orders-cache"
  redis_subnet_group  = "acme-homologacao-cache-subnets"
  vpc_id              = "vpc-0a1b2c3d4e5f67890"
  allowed_cidr_blocks = ["10.20.0.0/16"]
  environment         = "homologacao"
}
```

Exemplo de produção com alarmes em `examples/basic`.
