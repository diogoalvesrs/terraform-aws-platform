# s3

Cria um bucket S3 privado, criptografado e com versionamento, lifecycle e Intelligent-Tiering opcionais.

## O que faz

- Bucket com bloqueio total de acesso público (sempre ligado, não configurável).
- Criptografia no servidor com `AES256` (padrão) ou `aws:kms`.
- Versionamento opcional, com expiração das versões não correntes (`noncurrent_version_expiration_days`, padrão 90 dias) para versões antigas não acumularem custo.
- Regras de lifecycle (transições de classe de armazenamento e expiração) com o recurso dedicado `aws_s3_bucket_lifecycle_configuration`.
- Configuração de Intelligent-Tiering opcional para arquivar objetos pouco acessados.
- Bucket policy opcional em JSON (por exemplo, para negar acesso sem TLS).
- Tags padrão via módulo [`finops-tags`](../finops-tags).

## Entradas

| Nome | Descrição | Tipo | Padrão | Obrigatório |
|------|-----------|------|--------|-------------|
| bucket_name | Nome do bucket | string | n/a | Sim |
| environment | Ambiente | string | n/a | Sim |
| versioning_enabled | Versionamento | bool | `false` | Não |
| encryption_algorithm | `AES256` ou `aws:kms` | string | `"AES256"` | Não |
| lifecycle_rules | Regras de lifecycle (`id`, `enabled`, `expiration_days`, `transitions`) | list(object) | `[]` | Não |
| noncurrent_version_expiration_days | Dias até apagar versões não correntes (só com versionamento; `null` desliga) | number | `90` | Não |
| intelligent_tiering_enabled | Liga o Intelligent-Tiering | bool | `false` | Não |
| intelligent_tiering_name | Nome da configuração | string | `"EntireBucket"` | Não |
| intelligent_tiering_config | Camadas (`access_tier`, `days`) | list(object) | `[]` | Não |
| bucket_policy | Bucket policy em JSON | string | `null` | Não |
| finops_owner, finops_env, finops_service, finops_workload, finops_cost_center | Repassadas ao `finops-tags` | string | `""` | Não |
| tags | Tags adicionais | map(string) | `{}` | Não |

## Saídas

| Nome | Descrição |
|------|-----------|
| bucket_id | Nome do bucket |
| bucket_arn | ARN do bucket |
| bucket_domain_name | Domínio do bucket |
| bucket_regional_domain_name | Domínio regional |

## Exemplo de uso

```hcl
module "notifications_archive" {
  source = "../../modules/s3"

  bucket_name = "acme-homologacao-notifications-archive"
  environment = "homologacao"

  intelligent_tiering_enabled = true
  intelligent_tiering_config = [
    { access_tier = "ARCHIVE_ACCESS", days = 90 },
  ]

  finops_service = "notifications"
}
```

Veja [examples/basic](examples/basic) (versionamento, lifecycle e policy que exige TLS).
