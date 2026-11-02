# finops-tags

Módulo lógico (não cria recursos) que calcula as tags padrão da organização para alocação de custos e governança. Todos os outros módulos deste repositório chamam o `finops-tags` internamente e aplicam o resultado em cada recurso.

## O que faz

- Normaliza o ambiente: aceita sinônimos (`prod`, `production`, `hml`, `homolog`, `dev`, `sandbox`, `shared-services` etc.) e padroniza como `producao`, `homologacao` ou `shared`. Como a organização tem só duas contas de workload, `dev` e `sandbox` caem em `homologacao`.
- Define o dono (`Owner`), com padrão `platform-team`.
- Deriva o centro de custo (`CostCenter`) a partir do dono quando ele não é informado: `platform-team` vira `platform`, `data-team` vira `data`, os demais viram `engineering`.
- Usa `identifier` como valor de `Service` e `Workload` quando eles não são informados.
- Valida tudo com `precondition` no output: um valor fora das listas permitidas falha no `plan`, antes de qualquer recurso ser criado.

Tags produzidas:

| Tag | Valor |
|-----|-------|
| Environment | `producao`, `homologacao` ou `shared` |
| Owner | `platform-team` (padrão), `payments-team` ou `data-team` |
| CostCenter | `platform`, `engineering` ou `data` |
| ManagedBy | `terraform` |
| Repository | `terraform-aws-platform` (padrão) |
| Service | serviço (ex.: `orders-api`) |
| Workload | workload (ex.: `orders-api`) |

## Entradas

| Nome | Descrição | Tipo | Padrão | Obrigatório |
|------|-----------|------|--------|-------------|
| finops_owner | Time dono do recurso | string | `""` (vira `platform-team`) | Não |
| finops_env | Ambiente já normalizado | string | `""` | Não* |
| raw_environment | Ambiente "cru" do módulo chamador, normalizado por sinônimos | string | `""` | Não* |
| finops_service | Serviço | string | `""` (usa identifier) | Não |
| finops_workload | Workload | string | `""` (usa identifier) | Não |
| finops_cost_center | Centro de custo | string | `""` (deriva do dono) | Não |
| identifier | Fallback de serviço e workload | string | `""` | Não |
| repository | Valor da tag Repository | string | `"terraform-aws-platform"` | Não |

\* Pelo menos um entre `finops_env` e `raw_environment` precisa resultar em um ambiente válido.

## Saídas

| Nome | Descrição |
|------|-----------|
| tags | Mapa com as tags padrão validadas |
| environment | Ambiente normalizado |
| owner | Time dono resolvido |
| cost_center | Centro de custo resolvido |

## Exemplo de uso

```hcl
module "tags" {
  source = "../finops-tags"

  raw_environment = var.environment
  finops_service  = "payments-worker"
  identifier      = "acme-producao-payments-worker"
}

resource "aws_sqs_queue" "this" {
  name = "acme-producao-payments-worker"
  tags = merge(module.tags.tags, { Name = "acme-producao-payments-worker" })
}
```

Veja também [examples/basic](examples/basic).
