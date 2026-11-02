# dlm

Cria uma política do Amazon Data Lifecycle Manager (DLM) para snapshots de volumes EBS de instâncias selecionadas por tag, com a role IAM necessária.

## O que faz

- Política `EBS_SNAPSHOT_MANAGEMENT` para instâncias com as tags de `target_tags`.
- Uma ou mais schedules com criação por intervalo ou cron, retenção por quantidade ou por tempo, fast snapshot restore, cópia entre regiões (com KMS opcional), compartilhamento com outras contas, arquivamento e depreciação.
- Scripts pré/pós snapshot via SSM (para snapshots consistentes com aplicação).
- Role IAM com o mínimo necessário: as permissões de `ec2:CopySnapshot`, KMS e SSM só entram quando alguma schedule precisa delas. `ec2:DeleteSnapshot` vale só para snapshots com a tag `aws:dlm:lifecycle-policy-id` (gravada pelo próprio DLM). Também aceita uma role existente (`execution_role_arn`).
- Validações no `plan`: `interval` ou `cron_expression` (nunca os dois), e `count` ou `interval` + `interval_unit` nas regras de retenção, fast restore e depreciação.
- Tags padrão via módulo `finops-tags`.

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `description` | string | (obrigatório) | Descrição da política (caracteres restritos). |
| `target_tags` | map(string) | (obrigatório) | Tags das instâncias alvo. |
| `schedules` | list(object) | (obrigatório) | Schedules do DLM (ver `variables.tf`). |
| `account_name` | string | (obrigatório) | Nome da conta (ex.: `acme-producao`). |
| `finops_env` | string | (obrigatório) | Ambiente. |
| `state` | string | `ENABLED` | ENABLED ou DISABLED. |
| `iam_role_name` | string | `DLM-Lifecycle-Role` | Nome da role criada. |
| `execution_role_arn` | string | `null` | Role existente (não cria IAM). |
| `resource_locations` | list(string) | `["CLOUD"]` | CLOUD, LOCAL_ZONE ou OUTPOST. |
| `exclude_boot_volume` | bool | `null` | Exclui o volume raiz. |
| `finops_owner`, `finops_service`, `finops_workload`, `finops_cost_center` | string | `""` | Repassadas ao módulo `finops-tags`. |
| `tags` | map(string) | `{}` | Tags adicionais. |

## Saídas

| Nome | Descrição |
|------|-----------|
| `policy_id` | ID da política. |
| `policy_arn` | ARN da política. |
| `iam_role_arn` | ARN da role usada. |
| `iam_role_name` | Nome da role criada (null se externa). |

## Exemplo de uso

```hcl
module "dlm_daily_snapshots" {
  source = "../../modules/dlm"

  description  = "Snapshots diarios das instancias com Backup true"
  account_name = "acme-producao"
  finops_env   = "producao"
  target_tags  = { Backup = "true" }

  schedules = [
    {
      name        = "daily-7d"
      create_rule = { interval = 24, times = ["03:00"] }
      retain_rule = { count = 7 }
    }
  ]
}
```

Exemplo com cópia entre regiões em `examples/basic`.

### Schedule com cron e scripts SSM

```hcl
schedules = [
  {
    name = "weekly-app-consistent"
    create_rule = {
      cron_expression = "cron(0 4 ? * SUN *)"
      scripts = [
        { execution_handler = "AWS_VSS_BACKUP" }
      ]
    }
    retain_rule = { interval = 4, interval_unit = "WEEKS" }
  }
]
```
