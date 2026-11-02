# secrets-manager

Cria um secret no AWS Secrets Manager com resource policy restritiva e versão inicial opcional. **Nenhum valor real de segredo passa pelo código Terraform.**

## O que faz

- Cria o secret com janela de recuperação configurável e chave KMS opcional.
- Anexa (por padrão) uma resource policy que:
  - libera acesso total ao administrador SSO (`AWSReservedSSO_AdministratorAccess_*`);
  - libera à role que roda o Terraform (detectada automaticamente pelo provider) só as ações de gestão (Create, Describe, Update, Put, Delete, Restore, tags, resource policy, rotação), sem `GetSecretValue`, e nega explicitamente a leitura do valor. A exceção é `create_initial_version = true`: o refresh da versão inicial precisa ler o valor;
  - libera leitura ao External Secrets Operator quando `secrets_eks = true`;
  - libera leitura (inclui `GetSecretValue`) a padrões ou ARNs exatos em `readonly_principal_patterns` (condição em `aws:PrincipalArn`, então a role não precisa existir antes);
  - aceita statements extras em `additional_principals`;
  - **nega explicitamente** qualquer outro principal, mesmo com permissão na identity policy.
- Cria (opcionalmente) a versão inicial do JSON com:
  - valores gerados com `random_password` para as chaves em `random_password_keys`;
  - placeholders (ex.: `CHANGE_ME`) para as chaves em `initial_secret_value`.
- Tags padrão via módulo [`finops-tags`](../finops-tags).

## Como os valores reais chegam ao secret

O módulo cria apenas a "casca" do secret. Os valores reais são preenchidos fora do Terraform e o `ignore_changes = [secret_string]` garante que o Terraform não os sobrescreva depois:

1. Valores que a plataforma pode inventar (tokens internos, senhas de serviço): use `random_password_keys`.
2. Valores que vêm de fora (chaves de parceiros, credenciais de terceiros): crie com placeholder em `initial_secret_value` e grave o valor real pelo console ou pela CLI, por exemplo:

   ```bash
   aws secretsmanager put-secret-value \
     --secret-id acme/homologacao/orders-api \
     --secret-string file://secret.json
   ```

   Gere o `secret.json` localmente, fora do repositório, e apague depois.

Atenção: valores gerados com `random_password` ficam no state do Terraform. Mantenha o bucket de state criptografado e com acesso restrito.

## Entradas

| Nome | Descrição | Tipo | Padrão | Obrigatório |
|------|-----------|------|--------|-------------|
| secret_name | Nome do secret | string | n/a | Sim |
| description | Descrição | string | `"Secret managed by Terraform"` | Não |
| environment | Ambiente (tag Environment) | string | `""` | Não* |
| recovery_window_in_days | Janela de recuperação (0 ou 7 a 30) | number | `7` | Não |
| kms_key_id | Chave KMS | string | `null` | Não |
| create_initial_version | Cria a versão inicial | bool | `true` | Não |
| initial_secret_value | Chaves com placeholders (sensível) | map(string) | `{}` | Não |
| random_password_keys | Chaves com valor aleatório | list(string) | `[]` | Não |
| random_password_length | Tamanho dos valores aleatórios | number | `32` | Não |
| management_policy | Anexa a resource policy restritiva | bool | `true` | Não |
| secrets_eks | Leitura pelo External Secrets Operator | bool | `false` | Não |
| readonly_principal_patterns | Padrões ou ARNs exatos com leitura (GetSecretValue) | list(string) | `[]` | Não |
| additional_principals | Statements Allow extras | list(object) | `[]` | Não |
| additional_policy_json | Policy JSON com statements extras (ex.: perímetro de rede) | string | `null` | Não |
| finops_owner, finops_env, finops_service, finops_workload, finops_cost_center | Repassadas ao `finops-tags` | string | `""` | Não |
| tags | Tags adicionais | map(string) | `{}` | Não |

\* Informe `environment` ou `finops_env`.

## Saídas

| Nome | Descrição |
|------|-----------|
| secret_arn | ARN do secret |
| secret_id | ID do secret |
| secret_name | Nome do secret |
| secret_version_id | ID da versão inicial (ou null) |

## Exemplo de uso

```hcl
module "payments_worker_secret" {
  source = "../../modules/secrets-manager"

  secret_name             = "acme/producao/payments-worker"
  environment             = "producao"
  recovery_window_in_days = 30

  random_password_keys = ["webhook_signing_key"]
  initial_secret_value = { gateway_api_key = "CHANGE_ME" }

  secrets_eks = true
  readonly_principal_patterns = [
    "arn:aws:iam::111111111111:role/*AWSReservedSSO_ReadOnly_*",
  ]

  finops_owner   = "payments-team"
  finops_service = "payments-worker"
}
```

Veja [examples/basic](examples/basic).

## Cuidados

- Com `management_policy = true`, quem não estiver na lista perde acesso ao secret. Confira se a role do Terraform e o administrador SSO são os esperados antes do primeiro apply.
- Não use `initial_secret_value` para valores reais, nem em arquivos `.tfvars`.
