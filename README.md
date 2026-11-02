# terraform-aws-platform

Infraestrutura AWS como código para uma plataforma de aplicações em Kubernetes (EKS), organizada em módulos reutilizáveis e stacks por ambiente, com plan e apply feitos pelo [Atlantis](https://www.runatlantis.io/) a partir de pull requests.

> Este repositório é um exemplo de portfólio. Todos os nomes, contas, domínios, redes e serviços são fictícios (organização `acme`). Cada tipo de recurso aparece uma vez, como modelo, no lugar das dezenas de instâncias de um ambiente real.

## Estrutura

```
.
├── atlantis.yaml                  # projetos do Atlantis (um por stack)
├── modules/                       # módulos reutilizáveis
│   ├── api-gateway  cloudfront-s3  dlm  dynamodb  ec2  ecr
│   ├── eks/{crossplane,fck-nat}  eks-hardening-pipeline
│   ├── elasticache-redis  elasticache-valkey  finops-tags  irsa  karpenter
│   └── rds  s3  secrets-manager  sns  sqs  vpc
├── environments/
│   ├── producao/                  # conta 111111111111
│   │   ├── global/{cloudfront-s3,dns,iam}
│   │   └── sa-east-1/{network,eks,karpenter,rds,elasticache,sqs,sns,s3,ecr,
│   │                  secrets-manager,dynamodb,ec2,api-gateway,lambda,
│   │                  backups,waf,monitoring}
│   └── homologacao/               # conta 222222222222, mesma estrutura com tamanhos menores
└── management/                    # conta de gerenciamento 000000000000
    ├── organizations              # organização, OU e SCP
    ├── sso                        # IAM Identity Center: grupo, permission set, atribuições
    └── security                   # CloudTrail organizacional
```

Cada módulo tem `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`, um `README.md` com entradas e saídas e um exemplo em `examples/basic`.

Cada stack tem seu próprio state (`backend.tf`), assume a role `acme-terraform-execution` da conta do ambiente (`providers.tf`) e consome os módulos locais.

## Contas e convenções

| Ambiente | Conta | Rede | Domínio |
|---|---|---|---|
| producao | 111111111111 | 10.10.0.0/16 | example.com |
| homologacao | 222222222222 | 10.20.0.0/16 | hml.example.com |
| management | 000000000000 | | |

- **Nomes:** `acme-<ambiente>-<serviço>`, por exemplo `acme-producao-orders-api`.
- **Região:** `sa-east-1`. A `us-east-1` aparece só para o certificado do CloudFront e para os serviços globais.
- **Tags:** o módulo `finops-tags` gera `Environment`, `Owner`, `CostCenter`, `ManagedBy` e `Repository`, que alimentam os relatórios de custo.
- **State:** fica em S3, um bucket por conta (`acme-terraform-state-<conta>`). O lock é nativo do S3 (`use_lockfile`), por isso as stacks pedem Terraform 1.10 ou mais novo. A tabela DynamoDB de lock, usada em versões anteriores, foi dispensada: o `dynamodb_table` do backend S3 está obsoleto desde o Terraform 1.11, e o lock no próprio bucket elimina um recurso a proteger e a pagar.
- **Segredos:** nunca ficam no código. O módulo `secrets-manager` cria o segredo vazio ou com senha aleatória, e o valor real é gravado fora do Terraform.

## Fluxo com o Atlantis

1. Crie uma branch e altere a stack ou o módulo.
2. Abra o pull request. A CI do GitHub roda `terraform fmt`, `validate`, `tflint` e `gitleaks`.
3. O Atlantis roda `plan` nos projetos afetados e comenta o resultado no PR. O `when_modified` de cada projeto inclui os módulos que ele usa, então mudar um módulo planeja todas as stacks que dependem dele.
4. Depois da revisão, comente `atlantis apply`. Com `automerge`, o PR é mesclado quando todos os applies terminam.

Na configuração do servidor, é recomendado exigir `approved` e `mergeable` antes do apply (ver `docs/atlantis-repos.yaml`).

## Rede: cargas só em subnets privadas

Cada ambiente tem uma VPC criada pelo módulo `vpc` na stack `network`. Todas as outras stacks leem a rede por `terraform_remote_state`.

- **Nenhuma carga em subnet pública:** a subnet pública existe só para o NAT Gateway. Não há IP público em instâncias nem load balancer público.
- **Saída para a internet por um NAT Gateway único** por ambiente, compartilhado por todas as zonas, com IP de saída fixo (`nat_public_ip`). Esse IP também serve de perímetro de rede nas policies (`aws:SourceIp`).
- **Camada `app`** (EKS, EC2, Lambda) e **camada `data`** (RDS, ElastiCache). A camada data só aceita conexões da camada app, nas portas de banco e cache, e não tem rota de saída.
- **VPC endpoints:**
  - S3 e DynamoDB por gateway, gratuitos, nos dois ambientes.
  - Produção: endpoints de interface só para ECR (`ecr.api`, `ecr.dkr`) e STS, em 2 zonas. Com o NAT único, se a zona do NAT cair, as outras zonas continuam baixando imagens e obtendo credenciais IRSA, então os pods seguem subindo.
  - Homologação: nenhum endpoint de interface. Tudo o que não é S3 ou DynamoDB sai pelo NAT.
- **Perímetro nos recursos:**
  - S3 e DynamoDB negam acesso que não venha do endpoint de gateway do ambiente.
  - Secrets Manager nega a leitura do segredo que não venha do IP do NAT.
  - ECR aceita, em produção, os endpoints `ecr.api`/`ecr.dkr` ou o IP do NAT; em homologação, só o IP do NAT. A role de deploy do GitHub Actions é exceção.
  - SQS e SNS negam acesso de outras VPCs e de fora da conta.
  - A role do Terraform é a exceção em todos.
- **API Gateway regional restrita ao NAT:** endpoint `REGIONAL`, sem VPC endpoint `execute-api`. A resource policy só aceita `execute-api:Invoke` vindo do IP do NAT do ambiente, e as rotas privadas continuam exigindo `AWS_IAM` (SigV4).
- **Acesso privado às aplicações:** o endpoint do EKS é privado e as EC2 são acessadas só pelo SSM, sem SSH.
- **DNS interno:** banco e cache ganham nomes na zona privada do ambiente (ex.: `orders-db.internal.example.com`).

## FinOps

| Decisão | Efeito no custo |
|---|---|
| Um NAT Gateway por ambiente, em vez de um por zona | corta o custo fixo do NAT pela quantidade de zonas; a troca é aceitar o NAT como ponto único de saída para a internet |
| S3 e DynamoDB por endpoint de gateway | gratuito, e o tráfego não passa pelo NAT (menos GB pago) |
| Endpoints de interface só ECR e STS, em 2 zonas, e só em produção | 3 endpoints em vez de 6 em produção e nenhum em homologação; o resto (Secrets Manager, Logs, SQS, SNS, API Gateway) sai pelo NAT |
| API Gateway regional com resource policy pelo IP do NAT | dispensa o endpoint `execute-api`, cobrado por hora e por zona |
| Retenção do CloudWatch Logs por ambiente: 90 dias em produção e 7 em homologação | vale para EKS, Lambda, access logs da API, monitoring e WAF |
| Logs do control plane do EKS só `audit` e `authenticator` em produção, nenhum em homologação | menos GB ingerido no CloudWatch, mantendo o rastreio de quem fez o quê |
| Flow logs em S3 (Parquet): produção com todo o tráfego por 365 dias, homologação só o rejeitado por 30 dias | bem mais barato que ingerir no CloudWatch Logs; o ciclo de vida só move para Standard-IA e Glacier IR quando a retenção passa do dia da transição |
| CloudTrail com log atual por 365 dias e versões antigas por 90 | trilha de 1 ano sem acumular cópias antigas; buckets com versionamento expiram versões antigas em 90 dias |
| SSE-S3 nos logs em vez de KMS | sem custo por requisição de chave |
| Homologação no mínimo: RDS `db.t4g.micro` sem Multi-AZ e com 1 dia de backup, Valkey com 1 nó `cache.t4g.micro`, node groups com mínimo 1 e nós Spot menores, DynamoDB on-demand sem PITR, 1 snapshot de EBS, sem alarmes de RDS, cache e API | o ambiente de testes custa uma fração do de produção |
| Produção mantém Multi-AZ, réplica, backups de 7 dias e alarmes | resiliência e rastreio sem exagero |
| Tags padrão (`finops-tags` e `default_tags`) em todos os recursos | custo separado por ambiente, dono e centro de custo |
| Lock do state no S3, sem DynamoDB | um recurso a menos |

## Karpenter

Os nós das aplicações são criados pelo [Karpenter](https://karpenter.sh/) (módulo `karpenter`, stack `karpenter` de cada ambiente). O EKS mantém só o node group `system`, pequeno e ON_DEMAND (2 nós em zonas diferentes em produção, 1 em homologação), com taint `CriticalAddonsOnly` para os addons e o controller do Karpenter.

- **O que faz:** cria o nó EC2 que cabe nos pods pendentes, escolhendo entre vários tipos de instância, e remove ou troca por menores os nós vazios ou subutilizados (consolidação).
- **Por que reduz custo:** prefere Spot, escolhe o tipo mais barato que atende à carga, não deixa nó ocioso esperando o scale down de um Auto Scaling Group e tem teto de CPU e memória por NodePool.
- **Resiliência em produção:** NodePool `apps` com `spot` e `on-demand`: quando falta capacidade Spot, o Karpenter usa on-demand automaticamente. A fila SQS de interrupção drena o nó antes de a AWS retomar o Spot, no máximo 10% dos nós mudam ao mesmo tempo e o controller roda em 2 réplicas nos nós `system`. Homologação usa só Spot, com teto baixo e consolidação em 30 segundos.
- **Endpoint privado:** o provider `helm` da stack fala com a API do cluster, que é só privada. O Atlantis precisa rodar dentro da VPC ou na rede compartilhada (peering); a stack `eks` libera a porta 443 do control plane para as duas origens (`cluster_api_from_vpc` e `cluster_api_from_shared_network`).
- **Migração de um cluster com node group de aplicações:** em PRs separados, para nenhum pod ficar sem nó. Primeiro `network` e `eks` (tags de descoberta e outputs, mantendo o node group antigo), depois `karpenter`, e só então o PR que remove o node group antigo.

## Destaques

- **EKS:** node groups com launch template (IMDSv2 e disco criptografado), addons gerenciados, IRSA e Pod Identity por serviço, e Crossplane. O módulo `eks/fck-nat` (NAT de baixo custo em EC2) é a alternativa mais barata ao NAT Gateway gerenciado; nas VPCs deste repositório a saída usa um NAT Gateway único por ambiente.
- **Hardening de nós:** um pipeline do EC2 Image Builder gera AMIs com um baseline de segurança alinhado ao CIS Benchmark, orquestrado por Lambda e EventBridge.
- **Dados:** RDS com parameter group, criptografia e alarmes. Valkey e Redis com criptografia em trânsito e em repouso. DynamoDB, SQS com DLQ e SNS.
- **Segurança:** WAF com regras gerenciadas e IP set, CloudTrail organizacional, SCP, IAM Identity Center e OIDC do GitHub Actions sem chaves de longa duração.
- **Backups:** políticas do DLM para snapshots de EBS.
- **FinOps:** tags padronizadas em todos os recursos.

## Como validar localmente

```bash
terraform fmt -check -recursive
terraform -chdir=modules/sqs init -backend=false && terraform -chdir=modules/sqs validate
tflint --init && tflint --recursive
pre-commit run --all-files
```
