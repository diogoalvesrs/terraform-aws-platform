# karpenter

Instala o [Karpenter](https://karpenter.sh/) num cluster EKS e cria o `EC2NodeClass` e os `NodePools` que ele usa para lançar os nós das aplicações.

## Karpenter

**O que faz:** observa os pods pendentes e cria, em segundos, o nó EC2 que melhor atende ao que eles pedem (CPU, memória, arquitetura, zona). Quando a carga cai, remove nós vazios e troca nós subutilizados por outros menores (consolidação). Os nós são renovados depois de `expire_after`.

**Por que reduz custo:**

- escolhe entre dezenas de tipos de instância o mais barato que cabe nos pods, em vez de um node group com tamanho fixo;
- prefere Spot, com desconto grande sobre on-demand;
- consolidação contínua: nó ocioso ou meio vazio sai, sem esperar o scale down de um Auto Scaling Group;
- `cpu_limit` e `memory_limit` por NodePool funcionam como teto de gasto.

**Resiliência em produção:** com `capacity_types = ["spot", "on-demand"]` o Karpenter usa Spot quando há capacidade e cai para on-demand automaticamente quando falta. A fila SQS de interrupção recebe o aviso de 2 minutos da AWS e o nó é drenado antes de sair. Os budgets de disrupção limitam quantos nós mudam ao mesmo tempo (ex.: 10%), e o controller roda em 2 réplicas no node group `system` (ON_DEMAND), nunca num nó criado por ele.

**Endpoint privado:** o endpoint do EKS é só privado. O provider `helm` precisa alcançar a API do cluster, então o Atlantis (ou quem rodar o plan) tem de estar dentro da VPC ou na rede compartilhada ligada por peering, com a porta 443 do control plane liberada para essa origem.

## O que cria

- **IAM e eventos**, pelo submódulo `terraform-aws-modules/eks/aws//modules/karpenter` (`~> 20.0`):
  - role do controller com **Pod Identity** (`enable_pod_identity` e `create_pod_identity_association`) e policy do Karpenter 1.x (`enable_v1_permissions`), mais as permissões que o submódulo 20.x ainda não traz (reservas de capacidade, placement groups, zonal shift e `iam:ListInstanceProfiles`);
  - role dos nós (com `AmazonSSMManagedInstanceCore`) e access entry `EC2_LINUX` no cluster;
  - fila SQS de interrupção criptografada e regras do EventBridge (interrupção Spot, rebalance, health e mudança de estado).
- **Helm:**
  - `karpenter-crd` (CRDs em release próprio, para que sejam atualizados junto com o controller);
  - `karpenter` (`oci://public.ecr.aws/karpenter/karpenter`) com `settings.clusterName`, `settings.interruptionQueue`, ServiceAccount, réplicas, requests e limits, e `nodeSelector`/`tolerations` para o node group `system`;
  - `karpenter-nodepools`, chart local em `charts/karpenter-nodepools`, com o `EC2NodeClass` e os `NodePools`. Usar um chart, e não `kubernetes_manifest`, evita depender dos CRDs já instalados no momento do plan.
- **EC2NodeClass:** AMI Amazon Linux 2023 por alias (`al2023@latest` por padrão; produção deve fixar a versão), subnets e security group escolhidos pela tag `karpenter.sh/discovery = <cluster>`, IMDSv2 obrigatório com hop limit 1, disco gp3 criptografado e as tags FinOps (o `default_tags` do provider não chega às instâncias criadas pelo Karpenter).
- **NodePools:** capacity types, arquitetura, categorias e geração de instância, vCPUs, limites de CPU e memória, `expireAfter`, `terminationGracePeriod`, labels, taints e disrupção (`WhenEmptyOrUnderutilized`, `consolidateAfter` e budgets).

O hash dos arquivos do chart local entra nos values do release, então qualquer edição nos templates aparece no plan.

## Pré-requisitos

- Cluster EKS com `authentication_mode` `API` ou `API_AND_CONFIG_MAP` e o addon `eks-pod-identity-agent`.
- Tag `karpenter.sh/discovery = <cluster>` nas subnets onde os nós podem subir e no security group dos nós (só nele, não no do cluster).
- Um node group gerenciado com label `workload = system` e taint `CriticalAddonsOnly` para o controller (ajustável em `controller_node_selector` e `controller_tolerations`).
- Providers `aws` e `helm` configurados pelo chamador; o módulo não declara provider.
- Service-linked role do Spot (`AWSServiceRoleForEC2Spot`) na conta.

## Versão

`karpenter_version` (padrão `1.14.3`, linha LTS). Antes de instalar, e antes de cada upgrade do EKS, confira a [matriz de compatibilidade](https://karpenter.sh/docs/upgrading/compatibility/): o EKS 1.34 pede Karpenter 1.6 ou mais novo. Atualize primeiro em homologação, um minor por vez, lendo o guia de upgrade de cada versão.

## Entradas

| Nome | Descrição | Tipo | Padrão |
|------|-----------|------|--------|
| cluster_name | Cluster EKS (também valor da tag de descoberta) | string | obrigatório |
| cluster_endpoint | Endpoint da API (`settings.clusterEndpoint`) | string | `null` |
| environment | `producao` ou `homologacao` | string | obrigatório |
| karpenter_version | Versão do chart e do controller | string | `1.14.3` |
| namespace / service_account | Onde roda o controller | string | `kube-system` / `karpenter` |
| controller_replicas | Réplicas do controller | number | `2` |
| controller_resources | Requests e limits do controller | object | 500m / 1Gi |
| controller_node_selector | nodeSelector do controller | map(string) | `{ workload = "system" }` |
| controller_tolerations | Tolerations do controller | list(object) | `CriticalAddonsOnly` |
| node_iam_role_additional_policies | Policies extras na role dos nós | map(string) | SSM |
| node_class_name | Nome do EC2NodeClass | string | `default` |
| ami_alias | Alias da AMI AL2023 | string | `al2023@latest` |
| node_volume_size | Disco raiz gp3 | string | `50Gi` |
| node_pools | NodePools por nome (ver `variables.tf`) | map(object) | obrigatório |
| enable_spot_termination | Fila SQS e regras do EventBridge | bool | `true` |
| helm_timeout | Espera de cada release (s) | number | `600` |
| finops_owner, finops_env, finops_service, finops_workload, finops_cost_center | Repassadas ao `finops-tags` | string | |
| node_tags / tags | Tags extras | map(string) | `{}` |

## Saídas

`controller_iam_role_arn`, `controller_iam_role_name`, `node_iam_role_name`, `node_iam_role_arn`, `interruption_queue_name`, `interruption_queue_arn`, `event_rules`, `namespace`, `service_account`, `karpenter_version`, `node_class_name`, `node_pool_names`.

## Exemplo

```hcl
module "karpenter" {
  source = "../../../../modules/karpenter"

  cluster_name = "acme-producao-eks"
  environment  = "producao"

  node_pools = {
    apps = {
      capacity_types    = ["spot", "on-demand"]
      instance_cpu      = ["4", "8", "16"]
      cpu_limit         = "64"
      memory_limit      = "256Gi"
      labels            = { workload = "apps" }
      consolidate_after = "5m"
      disruption_budgets = [{ nodes = "10%" }]
    }
  }
}
```

Exemplo completo, com os providers, em [`examples/basic`](examples/basic).
