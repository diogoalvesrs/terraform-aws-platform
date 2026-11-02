# sqs

Cria uma fila SQS (Standard ou FIFO) com dead-letter queue, criptografia gerenciada pelo SQS, long polling e integrações opcionais com SNS e Lambda.

## O que faz

- Fila principal e DLQ, ambas com criptografia SSE gerenciada pelo SQS. Retenção de 4 dias na fila principal e 14 dias na DLQ (configuráveis), para dar tempo de investigar falhas.
- Redrive para a DLQ após `max_receive_count` recebimentos (padrão 5).
- Long polling (`receive_wait_time_seconds = 20`) na fila principal, reduzindo chamadas vazias e custo.
- Suporte a FIFO, deduplicação por conteúdo e modo de alta vazão.
- Policies da fila e da DLQ negam qualquer chamada sem TLS (`aws:SecureTransport = false`).
- Policy da fila restrita à conta atual, com contas adicionais (`additional_aws_accounts`) ou, de preferência, principals específicos (`additional_principal_arns`).
- Assinatura em tópicos SNS (`sns_subscription_topic_arns`): cria a subscription com `redrive_policy` apontando para a DLQ (entregas que o SNS não consegue fazer não se perdem) e libera `SQS:SendMessage` só para esses tópicos, na fila e na DLQ.
- Alarmes opcionais (com `alarm_sns_topic_arn`): mensagens visíveis na DLQ > 0 e idade da mensagem mais antiga da fila principal acima de `oldest_message_age_threshold_seconds`, com aviso ao disparar e ao normalizar.
- Gatilho opcional de Lambda (`trigger_lambda`).
- Tags padrão via módulo [`finops-tags`](../finops-tags).

Nome das filas: `<app_name>-<app_local>` e `<app_name>-<app_local>-dlq` (com `.fifo` quando FIFO). Com `queue_name_override`, a fila usa o nome exato e a DLQ recebe o sufixo `_dlq`.

## Entradas

| Nome | Descrição | Tipo | Padrão | Obrigatório |
|------|-----------|------|--------|-------------|
| app_name | Aplicação | string | n/a | Sim |
| app_local | Ambiente | string | n/a | Sim |
| fifo | Filas FIFO | bool | n/a | Sim |
| visibility_timeout_seconds | Visibility timeout (s) | number | n/a | Sim |
| queue_name_override | Nome exato da fila | string | `null` | Não |
| message_retention_seconds | Retenção da fila principal (s) | number | `345600` (4 dias) | Não |
| dlq_message_retention_seconds | Retenção da DLQ (s) | number | `1209600` (14 dias) | Não |
| enable_dlq | Liga o redrive para a DLQ | bool | `true` | Não |
| max_receive_count | Recebimentos antes da DLQ | number | `5` | Não |
| max_message_size | Tamanho máximo (bytes) | number | `262144` | Não |
| high_throughput | Alta vazão FIFO | bool | `false` | Não |
| content_based_deduplication | Deduplicação por conteúdo (só FIFO) | bool | `false` | Não |
| additional_aws_accounts | Contas com acesso | list(string) | `[]` | Não |
| additional_principal_arns | Principals com acesso | list(string) | `[]` | Não |
| additional_principal_actions | Ações para esses principals | list(string) | `["SQS:*"]` | Não |
| sns_subscription_topic_arns | Tópicos SNS a assinar | list(string) | `[]` | Não |
| sns_raw_message_delivery | Entrega sem envelope SNS | bool | `false` | Não |
| trigger_lambda | Função Lambda acionada | string | `null` | Não |
| additional_policy_statements | Statements extras sem Resource, aplicados à fila e à DLQ | any | `[]` | Não |
| finops_env, finops_service, finops_workload, finops_owner, finops_cost_center | Repassadas ao `finops-tags` | string | `null` | Não |
| tags | Tags adicionais | map(string) | `{}` | Não |
| alarm_sns_topic_arn | Tópico SNS dos alarmes (vazio não cria) | string | `""` | Não |
| oldest_message_age_threshold_seconds | Idade da mensagem mais antiga que dispara o alarme (s) | number | `3600` | Não |

## Saídas

| Nome | Descrição |
|------|-----------|
| queue_arn | ARN da fila |
| queue_url | URL da fila |
| queue_id | ID da fila |
| queue_name | Nome da fila |
| queue_dlq_arn | ARN da DLQ |
| queue_dlq_url | URL da DLQ |
| queue_dlq_name | Nome da DLQ |

## Exemplo de uso

```hcl
module "notifications_queue" {
  source = "../../modules/sqs"

  app_name                   = "notifications"
  app_local                  = "homologacao"
  fifo                       = true
  content_based_deduplication = true
  visibility_timeout_seconds = 30

  additional_principal_arns = [
    "arn:aws:iam::222222222222:role/notifications-role-homologacao",
  ]
  additional_principal_actions = ["SQS:SendMessage", "SQS:ReceiveMessage", "SQS:DeleteMessage"]
}
```

Veja [examples/basic](examples/basic) (fila Standard assinada em um tópico SNS).

## Observações

- O tópico SNS precisa existir antes do apply da fila (normalmente em outro stack).
- Com Lambda, `visibility_timeout_seconds` deve ser maior ou igual ao timeout da função (a AWS recomenda 6 vezes).
- Mensagens acima de 256 KB exigem o provider aws 6.x; este repositório fixa `~> 5.0`.
