# eks

Submódulos de apoio a clusters EKS. Cada pasta é um módulo independente, com `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`, README e `examples/basic`.

| Submódulo | O que faz |
|-----------|-----------|
| [`crossplane`](crossplane/README.md) | Role IAM do provider AWS do Crossplane via EKS Pod Identity, com policies restritas por região, prefixo e tag, e permissions boundary para as roles que ele criar. |
| [`fck-nat`](fck-nat/README.md) | Instância NAT de baixo custo (fck-nat) com Elastic IP e rotas default das subnets privadas. |

O cluster EKS em si (control plane, node groups, add-ons) fica nas stacks de `environments/`, que consomem estes submódulos.

## Uso

```hcl
module "crossplane_iam" {
  source       = "../../modules/eks/crossplane"
  cluster_name = "acme-producao-eks"
}

module "fck_nat" {
  source           = "../../modules/eks/fck-nat"
  name             = "acme-homologacao-fck-nat"
  vpc_id           = module.vpc.vpc_id
  vpc_cidr         = "10.20.0.0/16"
  public_subnet_id = module.vpc.public_subnets[0]
  ami_owners       = [var.fck_nat_ami_owner]
}
```
