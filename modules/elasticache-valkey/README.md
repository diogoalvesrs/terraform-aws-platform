# elasticache-valkey

Cria um replication group do ElastiCache com engine **Valkey** (alternativa de código aberto compatível com Redis), um security group dedicado e alarmes do CloudWatch.

## O que faz

- Replication group Valkey com failover automático quando há mais de um nó ou Multi-AZ ligado.
- Criptografia em repouso e em trânsito (TLS) ligadas por padrão, com suporte a `auth_token` e à estratégia de rotação (`ROTATE`), que permite trocar a senha sem derrubar clientes.
- Security group que libera só a porta do Valkey para os CIDRs informados, com regras extras opcionais (cada uma com descrição própria, por exemplo para separar o CIDR da VPN).
- Snapshots automáticos (`snapshot_retention_limit`, `snapshot_window`) e janela de manutenção fixa (`maintenance_window`).
- Alarmes por nó (dimensão `CacheClusterId` de cada member cluster, `<valkey_name>-001`, `-002`...): CPU, EngineCPUUtilization, memória, Evictions, conexões e, quando há réplica, ReplicationLag. Avisam ao disparar e ao normalizar. São criados automaticamente em produção (`producao`, `prod` ou `production`), podem ser forçados ou desligados com `cloudwatch_alarm_enabled` e exigem `sns_topic_arn`.
- Tags padrão via módulo [`finops-tags`](../finops-tags).

## Entradas

| Nome | Descrição | Tipo | Padrão | Obrigatório |
|------|-----------|------|--------|-------------|
| valkey_name | Nome do replication group | string | n/a | Sim |
| valkey_subnet_group | Subnet group do ElastiCache | string | n/a | Sim |
| vpc_id | VPC do security group | string | n/a | Sim |
| allowed_cidr_blocks | CIDRs autorizados | list(string) | n/a | Sim |
| environment | Ambiente | string | n/a | Sim |
| valkey_node_type | Tipo de nó | string | `"cache.t4g.micro"` | Não |
| num_cache_nodes | Quantidade de nós | number | `1` | Não |
| multi_az_enabled | Multi-AZ com failover | bool | `false` | Não |
| valkey_engine_version | Versão do engine | string | `"8.2"` | Não |
| valkey_parameter_group_name | Parameter group | string | `"default.valkey8"` | Não |
| valkey_port | Porta | number | `6379` | Não |
| snapshot_retention_limit | Dias de snapshot (0 desliga) | number | `1` | Não |
| snapshot_window | Janela do snapshot (UTC) | string | `"03:00-04:00"` | Não |
| maintenance_window | Janela de manutenção (UTC) | string | `"sun:05:00-sun:06:00"` | Não |
| at_rest_encryption_enabled | Criptografia em repouso | bool | `true` | Não |
| transit_encryption_enabled | TLS | bool | `true` | Não |
| transit_encryption_mode | `preferred` ou `required` | string | `"required"` | Não |
| auth_token | Senha AUTH (sensível) | string | `null` | Não |
| auth_token_update_strategy | `SET`, `ROTATE` ou `DELETE` | string | `"ROTATE"` | Não |
| additional_ingress_rules | Regras extras de ingress | list(object) | `[]` | Não |
| enable_cloudwatch_alarms | Chave geral dos alarmes | bool | `true` | Não |
| cloudwatch_alarm_enabled | Força ou desliga alarmes | bool | `null` | Não |
| sns_topic_arn | Tópico SNS dos alarmes | string | `""` | Não |
| cpu_threshold | Limite de CPU (%) | number | `80` | Não |
| engine_cpu_threshold | Limite de EngineCPUUtilization (%) | number | `80` | Não |
| evictions_threshold | Evictions em 5 minutos | number | `100` | Não |
| replication_lag_threshold | ReplicationLag (s), só com réplica | number | `30` | Não |
| memory_usage_threshold | Limite de memória (%) | number | `90` | Não |
| current_connections_threshold | Limite de conexões | number | `50` | Não |
| finops_owner, finops_env, finops_service, finops_workload, finops_cost_center | Repassadas ao `finops-tags` | string | `""` | Não |
| tags | Tags adicionais | map(string) | `{}` | Não |

## Saídas

| Nome | Descrição |
|------|-----------|
| valkey_endpoint | Endpoint primário (escrita) |
| valkey_reader_endpoint | Endpoint de leitura |
| valkey_port | Porta |
| valkey_security_group_id | ID do security group |
| valkey_cluster_id | ID do replication group |
| cloudwatch_alarms_enabled | Se os alarmes foram criados |
| member_cluster_ids | IDs dos nós (CacheClusterId) usados nos alarmes |

## Exemplo de uso

```hcl
module "orders_cache" {
  source = "../../modules/elasticache-valkey"

  valkey_name         = "acme-producao-orders-api-cache"
  valkey_subnet_group = "acme-producao-cache-subnets"
  vpc_id              = module.vpc.vpc_id
  allowed_cidr_blocks = ["10.10.0.0/16"]
  environment         = "producao"

  num_cache_nodes  = 2
  multi_az_enabled = true
  auth_token       = random_password.valkey_auth.result

  finops_service = "orders-api"
  sns_topic_arn  = module.alerts.topic_arn
}
```

Veja [examples/basic](examples/basic).

## Observações

- Ao migrar um cluster existente sem TLS, use `transit_encryption_mode = "preferred"` durante a transição dos clientes e depois volte para `required`.
- O `auth_token` fica no state do Terraform (no `random_password` e no atributo do replication group). Proteja o bucket de state (criptografia e acesso restrito), gere o token com `random_password` e grave-o num segredo do Secrets Manager para a aplicação ler, como faz a stack `elasticache`.
