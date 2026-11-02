# rds

Cria uma instância **RDS** (PostgreSQL ou MySQL) com subnet group, security group, parameter group, senha master gerenciada pelo RDS no Secrets Manager e alarmes do CloudWatch.

## O que faz

- Instância RDS com storage criptografado por padrão, storage autoscaling (`max_allocated_storage`) e acesso público desligado.
- Senha master gerada e guardada pelo próprio RDS no Secrets Manager (`manage_master_user_password = true`), com rotação gerenciada. A senha não passa pelo Terraform nem fica no state; o ARN do segredo sai em `master_user_secret_arn`.
- Security group que libera só a porta do banco para os CIDRs informados (a validação recusa `0.0.0.0/0`).
- Parameter group próprio (família derivada do engine, com `name_prefix` e `create_before_destroy` para trocar de família num upgrade major) ou um parameter group existente via `parameter_group_name_override`, útil ao importar instâncias legadas.
- Snapshot final nomeado automaticamente quando `skip_final_snapshot = false`.
- Alarmes do CloudWatch: CPU (3 de 3 períodos de 5 minutos), espaço livre (crítico e aviso, em percentual de `max_allocated_storage`, o teto do autoscaling; sem dado conta como violação), DiskQueueDepth, memória livre, swap, conexões e, com Performance Insights, DBLoad e DBLoadCPU. Todos avisam ao disparar e ao normalizar (`ok_actions`) e têm `treat_missing_data` explícito.
- Os alarmes são criados automaticamente em produção (`producao`, `prod` ou `production`), podem ser forçados ou desligados com `cloudwatch_alarm_enabled` e exigem `sns_topic_arn`.
- Tags padrão via módulo [`finops-tags`](../finops-tags).

## Entradas

| Nome | Descrição | Tipo | Padrão | Obrigatório |
|------|-----------|------|--------|-------------|
| identifier | Identificador da instância | string | n/a | Sim |
| db_name | Nome do banco | string | n/a | Sim |
| vpc_id | VPC do security group | string | n/a | Sim |
| subnet_ids | Subnets privadas (2 ou mais) | list(string) | n/a | Sim |
| allowed_cidr_blocks | CIDRs autorizados | list(string) | n/a | Sim |
| environment | Ambiente | string | n/a | Sim |
| engine | `postgres` ou `mysql` | string | `"postgres"` | Não |
| engine_version | Versão do engine, só a major (ex.: `"17"`); as minors vêm do `auto_minor_version_upgrade` | string | `"17"` | Não |
| instance_class | Classe da instância | string | `"db.t4g.micro"` | Não |
| port | Porta | number | `5432` | Não |
| multi_az | Multi-AZ | bool | `false` | Não |
| allocated_storage / max_allocated_storage | Storage em GB | number | `20` / `25` | Não |
| storage_type | Tipo de storage | string | `"gp3"` | Não |
| storage_encrypted | Criptografia do storage | bool | `true` | Não |
| username | Usuário master | string | `"admin"` | Não |
| parameters | Parâmetros do parameter group | list(object) | `[]` | Não |
| parameter_group_family | Família do parameter group (`null` usa postgres17 ou mysql8.4) | string | `null` | Não |
| parameter_group_name_override | Parameter group existente | string | `null` | Não |
| backup_retention_period | Dias de backup | number | `1` | Não |
| backup_window / maintenance_window | Janelas (UTC) | string | `"03:00-04:00"` / `"Mon:00:00-Mon:03:00"` | Não |
| deletion_protection | Proteção contra exclusão | bool | `false` | Não |
| skip_final_snapshot | Pula o snapshot final | bool | `true` | Não |
| copy_tags_to_snapshot | Copia tags para snapshots | bool | `false` | Não |
| apply_immediately | Aplica mudanças na hora | bool | `true` | Não |
| allow_major_version_upgrade / auto_minor_version_upgrade | Upgrades | bool | `false` / `true` | Não |
| publicly_accessible | IP público | bool | `false` | Não |
| performance_insights_enabled / performance_insights_retention_period | Performance Insights | bool / number | `false` / `7` | Não |
| monitoring_interval / monitoring_role_arn | Enhanced Monitoring | number / string | `0` / `null` | Não |
| enable_cloudwatch_alarms | Chave geral dos alarmes | bool | `true` | Não |
| cloudwatch_alarm_enabled | Força ou desliga alarmes | bool | `null` | Não |
| sns_topic_arn | Tópico SNS dos alarmes | string | `""` | Não |
| cpu_threshold | CPU (%) | number | `90` | Não |
| storage_critical_percentage / storage_warning_percentage | Espaço livre (% de `max_allocated_storage`) | number | `10` / `15` | Não |
| disk_queue_depth_threshold | DiskQueueDepth | number | `8` | Não |
| freeable_memory_threshold / swap_threshold | Memória e swap (bytes) | number | `150000000` / `200000000` | Não |
| dbload_cpu_threshold / dbload_threshold | DBLoad | number | `1.5` / `2.0` | Não |
| database_connections_threshold | Conexões | number | `20` | Não |
| finops_owner, finops_env, finops_service, finops_workload, finops_cost_center | Repassadas ao `finops-tags` | string | `""` | Não |
| tags | Tags adicionais | map(string) | `{}` | Não |

## Saídas

| Nome | Descrição |
|------|-----------|
| endpoint | Endpoint (host:porta) |
| address | Hostname sem a porta (para registros DNS) |
| port | Porta |
| db_name | Nome do banco |
| username | Usuário master |
| arn | ARN da instância |
| identifier | Identificador |
| db_instance_id | ID da instância |
| master_user_secret_arn | ARN do segredo da senha master (gerenciado pelo RDS) |
| security_group_id | ID do security group |
| subnet_group_id | ID do subnet group |
| parameter_group_name | Parameter group criado |
| cloudwatch_alarms_enabled | Se os alarmes foram criados |
| cpu_alarm_name / storage_critical_alarm_name / storage_warning_alarm_name | Nomes dos alarmes principais |

## Exemplo de uso

```hcl
module "payments_db" {
  source = "../../modules/rds"

  identifier = "acme-homologacao-payments-worker-db"
  engine     = "mysql"
  engine_version = "8.4"
  port       = 3306
  db_name    = "payments"

  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.private_subnet_ids
  allowed_cidr_blocks = ["10.20.0.0/16"]
  environment         = "homologacao"

  parameters = [
    { name = "character_set_server", value = "utf8mb4" },
    { name = "require_secure_transport", value = "ON" },
  ]

  finops_owner   = "payments-team"
  finops_service = "payments-worker"
}
```

Veja [examples/basic](examples/basic) (PostgreSQL de produção com alarmes).

## Observações

- A senha master não fica no state: as aplicações leem o segredo `master_user_secret_arn` (ou, melhor, usam usuários próprios criados no banco). Ao migrar uma instância que tinha senha definida pelo Terraform, o primeiro apply troca a senha pela gerenciada.
- Para MySQL, ajuste `port = 3306` e `engine_version`.
- Em produção, use `deletion_protection = true`, `skip_final_snapshot = false` e retenção de backup maior que 1 dia.
