# ecr

Cria um repositório no Amazon ECR com varredura de imagens, criptografia e lifecycle policy.

## O que faz

- Repositório ECR com mutabilidade de tags configurável (recomendado `IMMUTABLE` em produção).
- Varredura de vulnerabilidades no push (`scan_on_push`, ligado por padrão).
- Criptografia AES256 ou KMS (chave própria opcional).
- Lifecycle policy opcional para expirar imagens antigas.
- Tags padrão via módulo `finops-tags`.

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `repository_name` | string | (obrigatório) | Nome do repositório. |
| `environment` | string | (obrigatório) | Ambiente. |
| `image_tag_mutability` | string | `MUTABLE` | MUTABLE ou IMMUTABLE. |
| `scan_on_push` | bool | `true` | Varredura no push. |
| `force_delete` | bool | `false` | Apaga mesmo com imagens. |
| `encryption_type` | string | `AES256` | AES256 ou KMS. |
| `kms_key_arn` | string | `null` | Chave KMS (com `KMS`). |
| `lifecycle_policy_rules` | list(object) | `[]` | Regras da lifecycle policy. |
| `repository_policy` | string | `null` | Policy de recurso do repositório (JSON). |
| `finops_owner`, `finops_env`, `finops_service`, `finops_workload`, `finops_cost_center` | string | `""` | Repassadas ao módulo `finops-tags`. |
| `tags` | map(string) | `{}` | Tags adicionais. |

## Saídas

| Nome | Descrição |
|------|-----------|
| `repository_url` | URL do repositório. |
| `ecr_repository_url` | Alias de `repository_url`. |
| `repository_arn` | ARN do repositório. |
| `repository_name` | Nome do repositório. |
| `repository_registry_id` | ID do registry. |

## Exemplo de uso

```hcl
module "orders_api_ecr" {
  source = "../../modules/ecr"

  repository_name      = "orders-api"
  environment          = "producao"
  image_tag_mutability = "IMMUTABLE"

  lifecycle_policy_rules = [
    {
      rulePriority = 1
      description  = "Mantem as 20 imagens mais recentes com prefixo v"
      selection = {
        tagStatus     = "tagged"
        tagPrefixList = ["v"]
        countType     = "imageCountMoreThan"
        countNumber   = 20
      }
      action = { type = "expire" }
    }
  ]
}
```

Exemplo completo em `examples/basic`.
