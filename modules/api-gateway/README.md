# api-gateway

Cria uma API REST no Amazon API Gateway a partir de uma especificação OpenAPI gerada dinamicamente, com todos os endpoints integrados (`aws_proxy`) a uma única Lambda.

## O que faz

- Monta o corpo OpenAPI 3.0.1 a partir de `api_endpoints`: cada path e método vira uma integração `aws_proxy` com a Lambda de backend.
- Adiciona em todo path um método `OPTIONS` com integração mock para CORS.
- Endpoints com `private = true` exigem API key no header `x-api-key`; os demais são públicos.
- Cria deployment (recriado sempre que o corpo OpenAPI muda), stage com o nome do ambiente, API key e usage plan (com throttling opcional).
- Domínio customizado regional com base path mapping (opcional, só quando `domain_name` é informado).
- Permissão para a API invocar a Lambda, restrita ao execution ARN desta API.
- Tags padrão via módulo `finops-tags`.

### Por que OpenAPI

Definir a API inteira em um único `body` evita dezenas de recursos `aws_api_gateway_method` e `aws_api_gateway_integration`. Adicionar um endpoint é só acrescentar uma chave no mapa.

Exemplo de expansão: o input `"/v1/orders/{id}" = { GET = { private = true } }` gera um bloco `get` com `security: [{ api_key: [] }]` e a integração com a Lambda, além do bloco `options` de CORS.

### Limitações

1. Uma única Lambda atende todos os endpoints.
2. CORS é sempre adicionado em todos os paths.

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
| `disable_execute_api_endpoint` | bool | `false` | Desabilita o endpoint execute-api padrão. |
| `cors_allow_origin`, `cors_allow_methods`, `cors_allow_headers` | string | ver `variables.tf` | Headers da resposta OPTIONS. |
| `throttle_settings` | object | `null` | `burst_limit` e `rate_limit` do usage plan. |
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
| `api_key_id` | ID da API key. |
| `api_key_value` | Valor da API key (sensível). |
| `usage_plan_id` | ID do usage plan. |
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
