# eks/crossplane

Cria a identidade IAM do provider AWS do Crossplane em um cluster EKS, com privilégio mínimo e permissions boundary para as roles que ele criar.

## O que faz

- Role `CrossplaneAWSRole-<cluster>` assumida via **EKS Pod Identity** (`pods.eks.amazonaws.com`), com trust restrito à conta e ao cluster (`aws:SourceAccount` e `aws:SourceArn`), e associada ao service account do provider (`crossplane-system/provider-aws` por padrão).
- `route53:ChangeResourceRecordSets` liberado só nas hosted zones de `route53_zone_ids` (no controller e no boundary). Sem zonas na lista, nenhum registro pode ser alterado; zonas criadas pelo próprio Crossplane também precisam entrar na lista.
- Policies inline por serviço (EC2/security groups, Route 53, ACM, IAM, EKS Pod Identity, S3, SQS, SNS, RDS e ECR opcional), todas restritas por:
  - região (`aws:RequestedRegion`);
  - prefixo de nome `crossplane-*` (S3, SQS, SNS, snapshots e roles), com `Deny` explícito para criar fora do prefixo;
  - tag `ManagedBy = crossplane` na criação (`aws:RequestTag`) e na alteração (`aws:ResourceTag`).
- **Permissions boundary** `CrossplaneBoundary-<cluster>`: teto de qualquer role filha. O Crossplane só cria roles `crossplane-*` com esse boundary, e nenhuma role pode remover ou trocar o boundary. O boundary nega `iam:*`, impedindo escalada de privilégio pelas filhas.
- Acesso opcional a buckets externos (leitura e escrita) e a roles de outras contas (`sts:AssumeRole`) apenas para as roles filhas.

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `cluster_name` | string | (obrigatório) | Cluster EKS. |
| `region` | string | `sa-east-1` | Região permitida. |
| `namespace` | string | `crossplane-system` | Namespace do provider. |
| `service_account` | string | `provider-aws` | Service account do provider. |
| `datalake_read_buckets` | list(string) | `[]` | Buckets externos com leitura. |
| `datalake_write_buckets` | list(string) | `[]` | Buckets externos com escrita. |
| `assume_role_targets` | list(string) | `[]` | Roles que as filhas podem assumir. |
| `passable_role_prefixes` | list(string) | `crossplane-`, `ExternalDNSRole-`, `CNPGBackupRole-` | Prefixos liberados em `iam:PassRole`. |
| `enable_ecr` | bool | `false` | Gerência de repositórios ECR. |
| `route53_zone_ids` | list(string) | `[]` | Hosted zones em que registros podem ser alterados. |
| `tags` | map(string) | `{}` | Tags. |

## Saídas

| Nome | Descrição |
|------|-----------|
| `role_arn`, `role_name` | Role do controller. |
| `boundary_arn` | Permissions boundary das roles filhas. |
| `managed_by_tag` | Valor da tag `ManagedBy`. |
| `pod_identity_association_id` | Associação de Pod Identity. |

## Exemplo de uso

```hcl
module "crossplane_iam" {
  source = "../../modules/eks/crossplane"

  cluster_name     = "acme-producao-eks"
  enable_ecr       = true
  route53_zone_ids = ["Z0123456789EXAMPLE"]
}
```

Nos manifestos do Crossplane, toda role criada deve usar `permissionsBoundary = <boundary_arn>`, nome com prefixo `crossplane-` e a tag `ManagedBy = crossplane`; caso contrário a criação é negada.

Exemplo completo em `examples/basic`.
