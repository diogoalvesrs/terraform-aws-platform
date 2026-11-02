# eks-hardening-pipeline

Esteira que gera e mantém AMIs com hardening (baseline de segurança alinhado ao CIS Benchmark) para os nodes de um cluster EKS, usando EC2 Image Builder e uma Lambda orquestradora.

A troca da AMI nos nodes não faz parte do módulo: é feita à parte, com janela de mudança planejada e plano de rollback (ver "Troca da AMI nos nodes").

## Como funciona

```
EventBridge (cron diário)            EventBridge (Image Builder: AVAILABLE / FAILED / CANCELLED)
        |                                              |
        v                                              v
  Lambda orchestrator ------------------------> Lambda orchestrator
  - versão do cluster (eks:DescribeCluster)     - AVAILABLE: tagueia AMI e snapshots, roda a retenção
  - AMI base por versão (SSM público da AWS)    - FAILED/CANCELLED: avisa no Slack com o motivo
  - recipe + distribution config por versão
  - imagebuilder:CreateImage
        |
        v
  Image Builder: instância temporária (subnet e SG dos nodes)
  - baixa s3://<bucket>/scripts/hardening.sh e executa (fase build)
  - checagens da fase validate
  - gera a AMI (volume raiz criptografado) e termina a instância
```

- Versões alvo: a versão atual do cluster e mais `versions_ahead` (padrão 2), para a AMI já existir antes do upgrade do control plane.
- Uma versão só é reconstruída quando muda a AMI base publicada pela AWS, o `component_version` ou o conteúdo de `scripts/hardening.sh` (tag `script-md5` da AMI).
- Recipes e distribution configurations são criadas pela Lambda em tempo de execução, porque dependem da AMI base e da versão do cluster. Elas não estão no state: antes de um `destroy`, apagar recipes, distribution configs, image versions e AMIs com o prefixo `name_prefix`, e esvaziar o bucket (versionado).

## Estrutura

| Arquivo | Conteúdo |
|---------|----------|
| `main.tf` | Tags, bucket de artefatos (módulo `s3` ou bucket existente) e publicação do script. |
| `iam.tf` | Roles da instância de build e da Lambda (privilégio mínimo). |
| `imagebuilder.tf` | Component e infrastructure configuration do Image Builder. |
| `eventbridge.tf` | Schedule diário e regra de conclusão de build. |
| `lambda.tf` | Lambda orquestradora e secret do webhook do Slack. |
| `components/os-hardening.yaml.tftpl` | Component do Image Builder (build + validate). |
| `scripts/hardening.sh` | Script de hardening executado na instância de build. |
| `lambda/orchestrator.py` | Código da Lambda. |

O zip da Lambda é gerado em `.build/` durante o plan; mantenha `.build/` no `.gitignore`.

## Script de hardening

`scripts/hardening.sh` é publicado no bucket pelo apply (`aws_s3_object`). Mudanças entram por merge request; depois do apply, a próxima execução reconstrói as AMIs. Principais controles:

- módulos de kernel e filesystems não usados desabilitados; `/tmp` e `/dev/shm` com `noexec,nosuid,nodev`;
- `gpgcheck` em todos os repositórios, sysctl de segurança, core dumps desligados, banners;
- chrony com Amazon Time Sync Service, remoção de serviços de rede desnecessários;
- firewall (nftables no AL2023, iptables no AL2) liberando só loopback, conexões estabelecidas, SSH opcional e `trusted_cidrs`;
- OSSEC (HIDS) com update diário que valida as regras e os daemons;
- ClamAV com scan diário de baixa prioridade e mensagens em syslog para metric filters;
- auditd com regras efetivas de trilha de auditoria, rsyslog e CloudWatch Agent + collectd;
- limpeza pré-AMI: logs, históricos, estado do cloud-init, host keys, `authorized_keys`, hostname e machine-id.

Parâmetros por ambiente, passados pelo component: `trusted_cidrs` e `cloudwatch_log_group_prefix`. O log na instância fica em `/var/log/os-hardening.log`.

## AMI gerada

- Nome: `<name_prefix>-eks-<versão>-<data>`.
- Volume raiz `root_volume_size_gib` (padrão 80 GiB) `gp3`, criptografado com `kms_key_arn` (ou `aws/ebs`). A chave precisa liberar a `AWSServiceRoleForAutoScaling` para os nodes subirem a partir da AMI.
- Tags: `pipeline`, `eks-version`, `base-ami-id`, `component-version`, `script-md5` e as tags padrão.

## Retenção

Depois de cada build com sucesso, mantém as `keep_last_per_version` AMIs mais recentes de cada versão do EKS e apaga as demais com seus snapshots, exceto as que:

- aparecem em qualquer versão de launch template da conta (node groups gerenciados);
- estão em uso por alguma instância não terminada (cobre nodes do Karpenter, que não mantém launch templates permanentes).

Limite conhecido: uma AMI fixada só num `EC2NodeClass` do Karpenter, sem nenhum node rodando com ela, não é protegida. Antes de depender dela num rollback, confira se ainda existe.

A Lambda só consegue apagar AMIs e snapshots com a tag `pipeline` desta esteira (condição no IAM). O mesmo vale para `ec2:CreateTags`: em AMIs, só nas que já têm a tag `pipeline` (gravada pelo Image Builder via `amiTags`, que recebe as tags padrão do módulo); em snapshots, que saem do Image Builder sem tags, só quando a própria requisição grava a tag `pipeline` desta esteira.

Ao atualizar o módulo a partir de uma versão sem a tag `pipeline` nas tags padrão, apague as distribution configurations `<name_prefix>-<versão>-dist` existentes: a Lambda as reaproveita pelo nome e, sem a tag nas `amiTags`, o tagueamento da AMI nova é negado. Elas são recriadas no próximo build.

## Notificações

Com `slack_notifications_enabled = true`, o módulo cria o secret `<name_prefix>-<cluster>/slack-webhook-url`, que precisa ser preenchido manualmente depois do primeiro apply. Mensagens: AMI nova (com o resultado da retenção), verificação diária sem novidade, build com falha ou cancelada, e erro na própria Lambda.

## Entradas

| Nome | Tipo | Padrão | Descrição |
|------|------|--------|-----------|
| `region` | string | (obrigatório) | Região da esteira e do cluster. |
| `eks_cluster_name` | string | (obrigatório) | Cluster cuja versão orienta as AMIs. |
| `build_subnet_id` | string | (obrigatório) | Subnet privada da instância de build. |
| `build_security_group_ids` | list(string) | (obrigatório) | SGs da instância de build. |
| `artifacts_bucket_name` | string | (obrigatório) | Bucket de artefatos. |
| `name_prefix` | string | `eks-hardening-pipeline` | Prefixo e tag `pipeline`. |
| `versions_ahead` | number | `2` | Versões minor à frente. |
| `ami_architecture` | string | `x86_64` | x86_64 ou arm64. |
| `keep_last_per_version` | number | `1` | AMIs mantidas por versão. |
| `schedule_expression` | string | `cron(0 12 * * ? *)` | Frequência da orquestração. |
| `component_version` | string | `1.0.0` | Versão do component. |
| `trusted_cidrs` | list(string) | `["10.10.0.0/16"]` | CIDRs liberados no firewall do node. |
| `cloudwatch_log_group_prefix` | string | `acme-eks-nodes` | Prefixo dos log groups. |
| `terminate_instance_on_failure` | bool | `true` | Termina a instância em falha. |
| `build_instance_types` | list(string) | `["t3.medium"]` | Tipos da instância de build. |
| `create_bucket` | bool | `true` | Cria o bucket ou usa existente. |
| `kms_key_arn` | string | `null` | Chave KMS da AMI. |
| `root_volume_size_gib` | number | `80` | Disco raiz da AMI. |
| `root_volume_type` | string | `gp3` | Tipo do disco raiz. |
| `lambda_timeout` | number | `300` | Timeout da Lambda (s). |
| `lambda_memory_size` | number | `256` | Memória da Lambda (MB). |
| `log_retention_days` | number | `30` | Retenção dos logs da Lambda. |
| `slack_notifications_enabled` | bool | `true` | Notificações no Slack. |
| `finops_owner`, `finops_env`, `finops_service`, `finops_workload`, `finops_cost_center` | string | `""` | Repassadas ao módulo `finops-tags` e ao módulo `s3`. |
| `tags` | map(string) | `{}` | Tags adicionais. |

## Saídas

| Nome | Descrição |
|------|-----------|
| `lambda_function_name`, `lambda_function_arn` | Lambda orquestradora. |
| `lambda_role_arn` | Role da Lambda. |
| `build_instance_role_arn` | Role da instância de build. |
| `component_arn` | Component do Image Builder. |
| `infrastructure_configuration_arn` | Infrastructure configuration. |
| `artifacts_bucket_id` | Bucket de artefatos. |
| `slack_webhook_secret_arn` | Secret do webhook (null se desligado). |
| `hardening_script_etag`, `hardening_script_version_id` | Versão publicada do script. |

## Exemplo de uso

```hcl
module "eks_hardening_pipeline" {
  source = "../../modules/eks-hardening-pipeline"

  region                   = "sa-east-1"
  eks_cluster_name         = "acme-producao-eks"
  build_subnet_id          = "subnet-0a1b2c3d4e5f67890"
  build_security_group_ids = ["sg-0a1b2c3d4e5f67890"]
  artifacts_bucket_name    = "acme-producao-eks-hardening-artifacts"
  trusted_cidrs            = ["10.10.0.0/16"]
  finops_env               = "producao"
}
```

Exemplo completo em `examples/basic`.

## Operação

Disparar fora do horário:

```bash
aws lambda invoke --region sa-east-1 \
  --function-name eks-hardening-pipeline-<cluster> --payload '{}' \
  --cli-binary-format raw-in-base64-out /dev/stdout
```

AMI mais recente de uma versão:

```bash
aws ec2 describe-images --owners self --region sa-east-1 \
  --filters Name=tag:pipeline,Values=eks-hardening-pipeline Name=tag:eks-version,Values=<versão> \
  --query 'sort_by(Images,&CreationDate)[-1].[ImageId,Name]'
```

Com `terminate_instance_on_failure = false`, a instância de build fica preservada quando a build falha (a mensagem no Slack traz o ID). Termine-a depois de investigar.

## Troca da AMI nos nodes

Fora deste módulo, com janela de mudança e rollback planejados:

- node groups gerenciados: `image_id` do launch template e `release_version` do node group na stack do cluster;
- Karpenter: `spec.amiSelectorTerms` do `EC2NodeClass`.
