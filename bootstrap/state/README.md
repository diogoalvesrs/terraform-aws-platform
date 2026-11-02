# bootstrap/state

Cria o bucket S3 que guarda o state do Terraform de uma conta AWS da org acme.
Roda uma vez por conta, antes de qualquer outra stack.

## O que é criado

- Bucket `acme-terraform-state-<account_id>` em `sa-east-1`
- Versionamento ligado e expiração de versões antigas após 90 dias
- Criptografia SSE-KMS com a chave gerenciada `aws/s3`
- Bloqueio total de acesso público e `BucketOwnerEnforced` (sem ACLs)
- Policy que nega acesso sem TLS e nega a exclusão do bucket
- `prevent_destroy` no bucket

## Uso

O provider assume a role `acme-terraform-execution` na conta informada.

```sh
terraform init
terraform apply -var account_id=111111111111 -var environment=producao
```

Para outra conta, use um diretório de trabalho ou workspace separado e troque as
variáveis (por exemplo `222222222222` / `homologacao`).

O backend é local porque o bucket ainda não existe na primeira execução. Depois
do primeiro apply, dá para mover o state para o próprio bucket trocando o
backend por `s3` e rodando `terraform init -migrate-state`.

## Lock

As stacks usam o lock nativo do S3 (`use_lockfile = true`, Terraform 1.10 ou
mais novo). Não há tabela DynamoDB para lock.

```hcl
terraform {
  backend "s3" {
    bucket       = "acme-terraform-state-111111111111"
    key          = "sa-east-1/vpc/terraform.tfstate"
    region       = "sa-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
```
