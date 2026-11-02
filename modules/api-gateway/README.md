# api-gateway

Cria uma API REST no Amazon API Gateway a partir de uma especificação OpenAPI gerada dinamicamente, com todos os endpoints integrados (`aws_proxy`) a uma única Lambda.

## O que faz

- Monta o corpo OpenAPI 3.0.1 a partir de `api_endpoints`: cada path e método vira uma integração `aws_proxy` com a Lambda de backend.
- Adiciona em todo path um método `OPTIONS` com integração mock para CORS.
- Endpoints com `private = true` exigem autorização `AWS_IAM`: a requisição precisa ser assinada com SigV4 por um principal IAM com `execute-api:Invoke`. Os demais não têm autorização (`NONE`). API key não é usada como controle de acesso.
- Tipo de endpoint `EDGE`, `REGIONAL` ou `PRIVATE` e resource policy opcional. As stacks do repositório usam `REGIONAL` com uma policy que só aceita `execute-api:Invoke` vindo do IP fixo do NAT do ambiente (`aws:SourceIp`), sem VPC endpoint `execute-api` (que é cobrado por hora e por zona).
- Cria deployment (recriado sempre que o corpo OpenAPI muda) e stage com o nome do ambiente, com access log em JSON num log group próprio (retenção padrão de 90 dias).
- `aws_api_gateway_method_settings` em todos os métodos: métricas detalhadas, throttling (`throttle_settings`) e logs de execução desligados.
- Alarmes opcionais (com `alarm_sns_topic_arn`): 5XXError e Latency p99, com aviso ao disparar e ao normalizar.
- Domínio customizado regional com base path mapping (opcional, só quando `domain_name` é informado).
- Permissão para a API invocar a Lambda, restrita ao execution ARN desta API.
- Tags padrão via módulo `finops-tags`.

### Por que OpenAPI

Definir a API inteira em um único `body` evita dezenas de recursos `aws_api_gateway_method` e `aws_api_gateway_integration`. Adicionar um endpoint é só acrescentar uma chave no mapa.

Exemplo de expansão: o input `"/v1/orders/{id}" = { GET = { private = true } }` gera um bloco `get` com `security: [{ sigv4: [] }]` (esquema `x-amazon-apigateway-authtype: awsSigv4`, ou seja, `AWS_IAM`) e a integração com a Lambda, além do bloco `options` de CORS.

### Limitações

1. Uma única Lambda atende todos os endpoints.
2. CORS é sempre adicionado em todos os paths.
3. O access log exige a role de CloudWatch Logs registrada nas settings do API Gateway da conta e região (`aws_api_gateway_account`), que fica fora do módulo (a stack `api-gateway` cria).

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `environment` | string | (obrigatório) | Ambiente; também é o nome do stage. |
| `app_name` | string | (obrigatório) | Nome da aplicação. |
| `lambda_arn_integration` | string | (obrigatório) | ARN da Lambda de backend. |
| `function_name` | string | (obrigatório) | Nome da Lambda (permissão de invocação). |
| `api_endpoints` | map(any) | exemplo `/v1/example` | Paths e métodos com `{ private = bool }`. |
| `description` | string | `null` | Descrição da API. |
| `endpoint_type` | string | `EDGE` | EDGE, REGIONAL ou PRIVATE. |
| `vpc_endpoint_ids` | list(string) | `[]` | VPC endpoints execute-api associados (só PRIVATE). |
| `resource_policy` | string | `null` | Resource policy da API (obrigatória para PRIVATE; em REGIONAL, restringe a origem, ex.: `aws:SourceIp`). |
| `disable_execute_api_endpoint` | bool | `false` | Desabilita o endpoint execute-api padrão. |
| `cors_allow_origin`, `cors_allow_methods`, `cors_allow_headers` | string | ver `variables.tf` | Headers da resposta OPTIONS. |
| `throttle_settings` | object | `null` | `burst_limit` e `rate_limit` aplicados a todos os métodos do stage. |
| `access_log_retention_days` | number | `90` | Retenção do log group de access logs (mínimo 1). |
| `alarm_sns_topic_arn` | string | `""` | Tópico SNS dos alarmes (vazio não cria). |
| `alarm_5xx_threshold` | number | `5` | Respostas 5XX em 5 minutos (2 períodos seguidos). |
| `alarm_latency_p99_ms` | number | `2000` | Latência p99 em ms (3 períodos de 5 minutos). |
| `domain_name` | string | `""` | Domínio customizado (opcional). |
| `certificate_arn` | string | `""` | Certificado ACM regional do domínio. |
| `finops_owner`, `finops_env`, `finops_service`, `finops_workload`, `finops_cost_center` | string | `""` | Repassadas ao módulo `finops-tags`. |
| `tags` | map(string) | `{}` | Tags adicionais. |

## Saídas

| Nome | Descrição |
|------|-----------|
| `rest_api_id` | ID da API REST. |
| `rest_api_execution_arn` | Execution ARN da API. |
| `stage_name` | Nome do stage. |
| `invoke_url` | URL de invocação do stage. |
| `access_log_group_name` | Log group dos access logs do stage. |
| `custom_domain_regional_domain_name` | Destino DNS do domínio customizado. |
| `custom_domain_regional_zone_id` | Hosted zone ID para registro alias. |

## Exemplo de uso

```hcl
module "orders_api_gateway" {
  source = "../../modules/api-gateway"

  app_name               = "orders-api"
  environment            = "producao"
  function_name          = "acme-producao-orders-api"
  lambda_arn_integration = "arn:aws:lambda:sa-east-1:111111111111:function:acme-producao-orders-api"
  domain_name            = "orders-api.example.com"
  certificate_arn        = "arn:aws:acm:sa-east-1:111111111111:certificate/11111111-2222-3333-4444-555555555555"

  api_endpoints = {
    "/v1/orders/{id}" = {
      "GET"    = { private = true }
      "DELETE" = { private = true }
    }
  }
}
```

Exemplo completo em `examples/basic`.
