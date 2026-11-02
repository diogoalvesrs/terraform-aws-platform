# cloudfront-s3

Publica um site estático (ou SPA) com bucket S3 privado servido por uma distribuição CloudFront usando Origin Access Control (OAC).

## O que faz

- Bucket S3 com bloqueio de acesso público, `BucketOwnerEnforced`, criptografia em repouso, versionamento opcional com expiração das versões não correntes (padrão 90 dias) e Intelligent Tiering opcional (não recomendado: objetos em ARCHIVE_ACCESS ou DEEP_ARCHIVE_ACCESS exigem restore e o GET do CloudFront falha).
- Origin Access Control (assinatura SigV4) para que só o CloudFront leia o bucket.
- Bucket policy com marcadores `{bucket_arn}` e `{cloudfront_arn}`; o padrão libera `s3:GetObject` apenas para esta distribuição e nega acesso sem TLS.
- Distribuição CloudFront com HTTP/2, IPv6, compressão, TLS mínimo `TLSv1.2_2021`, certificado ACM (us-east-1) e WAF opcional.
- Fallback de SPA: 403 do S3 devolve `index.html` com status 200.
- Response headers policy opcional (CORS, CSP e headers customizados).
- Tags padrão via módulo `finops-tags`.

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `bucket_name` | string | (obrigatório) | Nome do bucket de origem. |
| `environment` | string | (obrigatório) | Ambiente. |
| `acm_certificate_arn` | string | (obrigatório) | Certificado ACM em us-east-1. |
| `domain_names` | list(string) | `[]` | CNAMEs da distribuição. |
| `comment` | string | `""` | Comentário da distribuição. |
| `default_root_object` | string | `index.html` | Objeto raiz e fallback do SPA. |
| `price_class` | string | `PriceClass_100` | Price class. |
| `cache_policy_id` | string | CachingOptimized | Cache policy gerenciada. |
| `viewer_protocol_policy` | string | `redirect-to-https` | Política de protocolo do viewer. |
| `web_acl_id` | string | `null` | WAFv2 opcional. |
| `bucket_policy` | string | leitura via OAC + TLS obrigatório | Policy com marcadores. |
| `versioning_enabled` | bool | `false` | Versionamento do bucket. |
| `noncurrent_version_expiration_days` | number | `90` | Dias até apagar versões não correntes (só com versionamento; `null` desliga). |
| `encryption_algorithm` | string | `AES256` | AES256 ou aws:kms. |
| `intelligent_tiering_enabled` | bool | `false` | Liga as camadas de arquivamento do Intelligent Tiering. Mantenha `false` em bucket de origem do CloudFront. |
| `intelligent_tiering_name` | string | `EntireBucket` | Nome da configuração. |
| `intelligent_tiering_config` | list(object) | `[]` | Camadas e dias. |
| `response_headers_policy` | object | `null` | CORS, CSP e headers customizados. |
| `finops_owner`, `finops_env`, `finops_service`, `finops_workload`, `finops_cost_center` | string | `""` | Repassadas ao módulo `finops-tags`. |
| `tags` | map(string) | `{}` | Tags adicionais. |

## Saídas

| Nome | Descrição |
|------|-----------|
| `bucket_id`, `bucket_arn` | Identificação do bucket. |
| `bucket_domain_name`, `bucket_regional_domain_name` | Domínios do bucket. |
| `cloudfront_distribution_id` | ID da distribuição (invalidações). |
| `cloudfront_distribution_arn` | ARN da distribuição. |
| `cloudfront_distribution_domain_name` | Domínio da distribuição. |
| `cloudfront_distribution_hosted_zone_id` | Zone ID para alias no Route 53. |
| `cloudfront_distribution_etag` | ETag atual da distribuição. |

## Exemplo de uso

```hcl
module "static_site" {
  source = "../../modules/cloudfront-s3"

  bucket_name         = "acme-producao-notifications-web"
  environment         = "producao"
  domain_names        = ["notifications.example.com"]
  acm_certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/11111111-2222-3333-4444-555555555555"
}
```

Exemplo completo em `examples/basic`.
