# AWS Multi-Ambiente (DEV / HOM / PROD) + GitOps por branch

Provisiona, via Terraform e GitHub Actions:

- **AWS Organizations** com uma conta por ambiente (DEV, HOM, PROD).
- **IAM Identity Center**: portal único de acesso, grupos, permission sets e atribuições.
- **Pipeline por branch**: cada branch aplica no seu ambiente, usando o mesmo módulo → ambientes idênticos.

## Como os ambientes ficam idênticos

Existe **uma única definição de ambiente** em `modules/workload/`. As três pastas em
`environments/` chamam esse mesmo módulo; só mudam os valores em `terraform.tfvars`
(CIDR, tamanhos, etc.) e o bucket de state. Não há código duplicado — logo, não há
como um ambiente "divergir" do outro por acidente.

Mapa branch → ambiente → conta:

| Branch    | Ambiente | Conta AWS   |
|-----------|----------|-------------|
| `develop` | DEV      | empresa-dev  |
| `homolog` | HOM      | empresa-hom  |
| `main`    | PROD     | empresa-prod |

O fluxo é: abrir PR → workflow `plan` mostra o diff do ambiente-alvo → ao dar merge,
o workflow `apply` provisiona naquele ambiente.

## Estrutura

```
.
├── foundation/            # Organizations, contas, Identity Center, roles OIDC de deploy
├── modules/
│   ├── github-oidc/       # provedor OIDC + role de deploy (uma branch por conta)
│   └── workload/          # o "molde" do ambiente (sua infra real vai aqui)
├── environments/
│   ├── dev/ hom/ prod/    # pastas finas: backend + tfvars + chamada ao módulo
└── .github/workflows/     # plan.yml (PR) e apply.yml (push)
```

## Passo a passo

### 1. Bootstrap (uma vez, manual)
1. Na conta que será a **management**, habilite o **IAM Identity Center** no console
   (Identity Center → Enable). É um clique — o Terraform não cria a instância.
2. Crie os **buckets de state** (um por conta) e ajuste os nomes em
   `foundation/versions.tf` e em cada `environments/*/versions.tf`
   (os campos começam com `REPLACE-`).

### 2. Aplicar a fundação
```bash
cd foundation
cp terraform.tfvars.example terraform.tfvars   # ajuste e-mails, github_org/repo
terraform init
terraform apply
```
Isso cria as 3 contas, o Identity Center e as roles de deploy. Ao final, veja:
```bash
terraform output github_deploy_role_arns
```

### 3. Configurar o GitHub
No repositório → Settings → Secrets and variables → Actions → **Variables**, crie:
- `AWS_ROLE_DEV`, `AWS_ROLE_HOM`, `AWS_ROLE_PROD` com os ARNs do output acima.

Crie as branches `develop`, `homolog` e `main`. Em Settings → Environments,
crie o environment `prod` com *Required reviewers* para exigir aprovação em produção.

### 4. Usar
Abra um PR para `develop` → veja o plano → faça merge → o `apply` provisiona a DEV.
Promova o mesmo código para `homolog` e depois `main` para replicar em HOM e PROD.

## O "link de acesso" de cada ambiente

É o **portal do IAM Identity Center** — uma URL única
(`https://<seu-subdominio>.awsapps.com/start`). O usuário loga uma vez e vê ali os
cards de DEV/HOM/PROD conforme os grupos a que pertence. A URL fica em
Identity Center → Settings; você pode personalizar o subdomínio.

Para adicionar pessoas: crie o usuário no Identity Center e coloque no grupo certo
(`Devs`, `QA`, `Admins`) — o acesso aos ambientes segue automaticamente as
atribuições definidas em `foundation/identity-center.tf`.
