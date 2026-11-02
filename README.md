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
│   ├── elasticache-redis  elasticache-valkey  finops-tags  irsa
│   └── rds  s3  secrets-manager  sns  sqs
├── environments/
│   ├── producao/                  # conta 111111111111
│   │   ├── global/{cloudfront-s3,dns,iam}
│   │   └── sa-east-1/{network,eks,rds,elasticache,sqs,sns,s3,ecr,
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
- **State:** fica em S3, um bucket por conta (`acme-terraform-state-<conta>`). O lock é nativo do S3 (`use_lockfile`), por isso as stacks pedem Terraform 1.10 ou mais novo.
- **Segredos:** nunca ficam no código. O módulo `secrets-manager` cria o segredo vazio ou com senha aleatória, e o valor real é gravado fora do Terraform.

## Fluxo com o Atlantis

1. Crie uma branch e altere a stack ou o módulo.
2. Abra o pull request. A CI do GitHub roda `terraform fmt`, `validate`, `tflint` e `gitleaks`.
3. O Atlantis roda `plan` nos projetos afetados e comenta o resultado no PR. O `when_modified` de cada projeto inclui os módulos que ele usa, então mudar um módulo planeja todas as stacks que dependem dele.
4. Depois da revisão, comente `atlantis apply`. Com `automerge`, o PR é mesclado quando todos os applies terminam.

Na configuração do servidor, é recomendado exigir `approved` e `mergeable` antes do apply (ver `docs/atlantis-repos.yaml`).

## Destaques

- **EKS:** node groups com launch template (IMDSv2 e disco criptografado), addons gerenciados, IRSA e Pod Identity por serviço, Crossplane e fck-nat como NAT de baixo custo.
- **Hardening de nós:** um pipeline do EC2 Image Builder gera AMIs com um baseline de segurança voltado a PCI DSS, orquestrado por Lambda e EventBridge.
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
