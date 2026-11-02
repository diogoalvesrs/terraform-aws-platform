# dynamodb

Cria uma tabela DynamoDB com TTL, PITR, GSI/LSI, streams, criptografia com CMK opcional e as tags padrão do repositório.

## O que faz

- Tabela on-demand (`PAY_PER_REQUEST`, padrão) ou provisionada.
- Valida no `plan`, antes de chegar na API: capacidade coerente com o modo de cobrança, atributos de chave faltando ou sobrando, e LSI sem `range_key`.
- Proteção contra delete e PITR ligados por padrão.
- Tags padrão via módulo `finops-tags`.

## Uso mínimo

```hcl
module "orders_table" {
  source = "../../modules/dynamodb"

  table_name = "acme-homologacao-orders"
  app_local  = "homologacao"
  hash_key   = "order_id"

  attributes = [
    { name = "order_id", type = "S" },
  ]
}
```

## Traduzindo um `aws dynamodb create-table`

| aws-cli | módulo |
|---|---|
| `--table-name X` | `table_name = "X"` |
| `--attribute-definitions AttributeName=a,AttributeType=S` | `attributes = [{ name = "a", type = "S" }]` |
| `AttributeName=a,KeyType=HASH` | `hash_key = "a"` |
| `AttributeName=b,KeyType=RANGE` | `range_key = "b"` |
| `--provisioned-throughput ReadCapacityUnits=5,WriteCapacityUnits=5` | `billing_mode = "PROVISIONED"` + `read_capacity = 5` + `write_capacity = 5` |
| `update-time-to-live Enabled=true,AttributeName=expires_at` | `ttl_attribute_name = "expires_at"` |
| `--endpoint-url http://localhost:8000` | não existe (só emulador local) |
| `--region` | vem do provider, não do módulo |

Cuidado com `--provisioned-throughput`: emuladores locais exigem o parâmetro, então muitos scripts têm `5/5` sem ninguém ter dimensionado nada. Trate como placeholder. Na dúvida, use `PAY_PER_REQUEST`.

## `attributes` só aceita atributos de chave

DynamoDB é schemaless. Em `attributes` entram exclusivamente os atributos usados como chave da tabela, chave de GSI ou range key de LSI. Declarar um a mais ou a menos faz a AWS devolver `ValidationException`; o módulo valida os dois casos no `plan`. O atributo de TTL não entra em `attributes`.

## Modo de cobrança

`PAY_PER_REQUEST` cobra por request, sem teto e sem tuning: é o padrão certo para tabela nova, tráfego irregular ou homologação. `PROVISIONED` é mais barato em volume alto e constante, mas sofre throttling acima da capacidade reservada.

O módulo não implementa Application Auto Scaling: Terraform não permite `ignore_changes` condicional, e ignorar capacidade sempre esconderia mudanças legítimas no modo provisionado. Se for preciso, use `aws_appautoscaling_target` e `aws_appautoscaling_policy` num módulo separado.

## Índices

GSI pode ser criado e removido a qualquer momento (o backfill numa tabela grande leva tempo). LSI só existe se criada junto com a tabela: adicionar depois força replace, ou seja, perda de dados.

## Entradas

| Nome | Tipo | Padrão | Descrição |
|---|---|---|---|
| `table_name` | string | (obrigatório) | Nome exato da tabela. |
| `app_local` | string | (obrigatório) | Ambiente, usado nas tags. |
| `hash_key` | string | (obrigatório) | Partition key. |
| `attributes` | list(object) | (obrigatório) | Atributos de chave `{ name, type }`. |
| `billing_mode` | string | `PAY_PER_REQUEST` | Ou `PROVISIONED`. |
| `range_key` | string | `null` | Sort key. |
| `read_capacity`, `write_capacity` | number | `null` | Só com `PROVISIONED`. |
| `ttl_attribute_name` | string | `null` | Habilita TTL. |
| `point_in_time_recovery_enabled` | bool | `true` | PITR de 35 dias. |
| `deletion_protection_enabled` | bool | `true` | Bloqueia delete. |
| `resource_policy` | string | `null` | Policy de recurso da tabela (JSON). |
| `server_side_encryption_kms_key_arn` | string | `null` | CMK opcional. |
| `stream_enabled` | bool | `false` | DynamoDB Streams. |
| `stream_view_type` | string | `NEW_AND_OLD_IMAGES` | Conteúdo do stream. |
| `table_class` | string | `STANDARD` | Ou `STANDARD_INFREQUENT_ACCESS`. |
| `global_secondary_indexes` | list(object) | `[]` | GSIs. |
| `local_secondary_indexes` | list(object) | `[]` | LSIs (imutáveis). |
| `finops_owner`, `finops_env`, `finops_service`, `finops_workload`, `finops_cost_center` | string | `null` | Repassadas ao módulo `finops-tags`. |
| `tags` | map(string) | `{}` | Tags adicionais. |

## Saídas

| Nome | Descrição |
|---|---|
| `table_name`, `table_id`, `table_arn` | Identificação da tabela. |
| `stream_arn`, `stream_label` | Stream (null se desligado). |
| `global_secondary_index_arns` | Mapa nome do GSI para ARN do índice. |

Para uma policy de IAM que também consulte índices, use `[table_arn, "${table_arn}/index/*"]`: o ARN da tabela sozinho não cobre Query em GSI.

## Exemplo

Tabela com GSI, TTL e stream em `examples/basic`.
