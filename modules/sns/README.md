# sns

Cria um tópico SNS (Standard ou FIFO) com criptografia em repouso ligada por padrão, topic policy restrita à conta e roles publicadoras opcionais.

## O que faz

- Tópico Standard ou FIFO (o sufixo `.fifo` é adicionado sozinho).
- Criptografia em repouso com a chave gerenciada `alias/aws/sns` por padrão.
- Topic policy padrão restrita à própria conta (`AWS:SourceOwner`), com Deny para qualquer chamada sem TLS (`aws:SecureTransport = false`) e statement opcional de `SNS:Publish` para roles específicas.
- Tags padrão via módulo [`finops-tags`](../finops-tags).

O módulo cria **apenas o tópico**. Para assinar uma fila, use o módulo [`sqs`](../sqs) com `sns_subscription_topic_arns`: ele cria a assinatura e libera o `SQS:SendMessage` para o tópico na policy da fila.

## Criptografia (SSE e KMS)

Com a chave gerenciada `alias/aws/sns`, principals da própria conta publicam e consomem sem permissões KMS extras. Serviços da AWS como EventBridge e CloudWatch **não** conseguem publicar em tópico com a chave gerenciada (a key policy dela não pode ser alterada); para eles, use uma CMK com key policy própria. Se usar uma **CMK**:

- publishers precisam de `kms:GenerateDataKey` e `kms:Decrypt` na chave;
- assinantes de outros serviços (ex.: filas SQS) precisam de `kms:Decrypt`, e a key policy da CMK precisa permitir.

`kms_master_key_id = null` desliga a criptografia (não recomendado).

## Entradas

| Nome | Descrição | Tipo | Padrão | Obrigatório |
|------|-----------|------|--------|-------------|
| topic_name | Nome do tópico (sem `.fifo`) | string | n/a | Sim |
| app_name | Aplicação dona do tópico | string | n/a | Sim |
| app_local | Ambiente | string | n/a | Sim |
| fifo | Tópico FIFO | bool | `false` | Não |
| content_based_deduplication | Deduplicação por conteúdo (só FIFO) | bool | `false` | Não |
| kms_master_key_id | Chave KMS (`null` desliga) | string | `"alias/aws/sns"` | Não |
| publisher_role_arns | Roles autorizadas a publicar | list(string) | `[]` | Não |
| additional_policy_statements | Statements extras sem Resource, somados à topic policy | any | `[]` | Não |
| finops_env, finops_service, finops_workload, finops_owner, finops_cost_center | Repassadas ao `finops-tags` | string | `null` | Não |
| tags | Tags adicionais | map(string) | `{}` | Não |

## Saídas

| Nome | Descrição |
|------|-----------|
| topic_arn | ARN do tópico |
| topic_name | Nome do tópico |
| topic_id | ID do tópico |

## Exemplo de uso

```hcl
module "notifications_topic" {
  source = "../../modules/sns"

  topic_name = "acme-homologacao-notifications"
  app_name   = "notifications"
  app_local  = "homologacao"

  fifo                        = true
  content_based_deduplication = true
}
```

Veja [examples/basic](examples/basic).
