# irsa

Cria uma role IAM para **IRSA** (IAM Roles for Service Accounts) no EKS. Com IRSA, os pods assumem uma role IAM pela ServiceAccount do Kubernetes, sem chaves de acesso guardadas no cluster.

## O que faz

- Lê o OIDC issuer do cluster EKS e monta a trust policy com `sts:AssumeRoleWithWebIdentity`.
- Restringe a trust policy ao namespace e à ServiceAccount (`StringEquals`) ou a uma lista de ServiceAccounts com curinga (`StringLike`), e exige `aud = sts.amazonaws.com`.
- Cria opcionalmente uma policy customizada a partir de JSON e anexa policies gerenciadas da AWS.
- Detecta a conta pela identidade do provider (funciona com `assume_role`, sem fixar ID de conta).
- Devolve a annotation pronta para a ServiceAccount.
- Tags padrão via módulo [`finops-tags`](../finops-tags).

Pré-requisito: o cluster EKS precisa ter o OIDC provider registrado no IAM.

## Entradas

| Nome | Descrição | Tipo | Padrão | Obrigatório |
|------|-----------|------|--------|-------------|
| name | Nome base da role e da policy | string | n/a | Sim |
| environment | Ambiente (vira sufixo do nome) | string | n/a | Sim |
| eks_cluster_name | Cluster EKS | string | n/a | Sim |
| namespace | Namespace da ServiceAccount | string | n/a | Sim |
| service_account_name | Uma ServiceAccount (exata) | string | `null` | Sim* |
| service_account_names | Lista de ServiceAccounts (aceita `*`) | list(string) | `null` | Sim* |
| policy_json | Policy customizada em JSON | string | `null` | Não |
| aws_managed_policy_arns | Policies gerenciadas a anexar | list(string) | `[]` | Não |
| aws_account_id | Conta do OIDC provider (autodetectada) | string | `null` | Não |
| aws_region | Região (informativo) | string | `"sa-east-1"` | Não |
| custom_role_name / custom_policy_name | Nomes customizados | string | `null` | Não |
| policy_description | Descrição da policy | string | `null` | Não |
| role_name_tag / policy_name_tag | Tag Name customizada | string | `null` | Não |
| finops_owner, finops_env, finops_service, finops_workload, finops_cost_center | Repassadas ao `finops-tags` | string | `""` | Não |
| tags | Tags adicionais | map(string) | `{}` | Não |

\* Informe `service_account_name` ou `service_account_names`.

## Saídas

| Nome | Descrição |
|------|-----------|
| iam_role_arn | ARN da role |
| iam_role_name | Nome da role |
| iam_policy_arn | ARN da policy customizada (ou null) |
| iam_policy_name | Nome da policy customizada (ou null) |
| aws_account_id | Conta usada na trust policy |
| oidc_issuer_url | OIDC issuer do cluster |
| service_account_annotations | Annotation `eks.amazonaws.com/role-arn` |

## Exemplo de uso

```hcl
module "orders_api_irsa" {
  source = "../../modules/irsa"

  name                 = "orders-api"
  environment          = "homologacao"
  eks_cluster_name     = "acme-homologacao-eks"
  namespace            = "orders-api"
  service_account_name = "orders-api"

  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = "arn:aws:secretsmanager:sa-east-1:222222222222:secret:acme/homologacao/orders-api-*"
    }]
  })
}
```

ServiceAccount correspondente no Kubernetes:

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: orders-api
  namespace: orders-api
  annotations:
    eks.amazonaws.com/role-arn: arn:aws:iam::222222222222:role/orders-api-role-homologacao
```

Veja [examples/basic](examples/basic).

## Boas práticas

- Uma role por serviço, com o mínimo de permissões e `Resource` específico.
- Evite curinga em `service_account_names` fora de casos controlados (ex.: jobs que geram ServiceAccounts com sufixo).
