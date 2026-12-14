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

Problemas já vistos na pipeline (OIDC, `use_lockfile`, bucket de state) e como
corrigir: [doc/pipeline-github-actions.md](doc/pipeline-github-actions.md).

Como o time acessa o Data Mesh (portal, Athena, Glue) e inclui tabelas novas:
[doc/datamesh-para-devs.md](doc/datamesh-para-devs.md).

Como **replicar esta arquitetura em outra empresa** (org AWS, repo, prefixos, OIDC, primeiro Apply):
[doc/replicar-para-outra-empresa.md](doc/replicar-para-outra-empresa.md).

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

### 1. Aplicar a fundação
Na organização já criada neste projeto, o bucket de state da fundação já existe.
Para uma organização nova, crie primeiro o bucket de state de management (ou use
state local no primeiro apply); só então configure o backend S3 e migre o state.

```bash
cd foundation
cp terraform.tfvars.example terraform.tfvars   # ajuste e-mails e github_org/repo
terraform init
terraform apply
```
Isso cria a OU, as contas, buckets de state e roles OIDC. A instância do
IAM Identity Center deve ser habilitada separadamente no console se o time
precisar do portal de acesso humano. Ao final, veja:
```bash
terraform output github_deploy_role_arns
```

### 2. Configurar o GitHub
No repositório → Settings → Secrets and variables → Actions → **Variables**, crie:
- `AWS_ROLE_DEV`, `AWS_ROLE_HOM`, `AWS_ROLE_PROD` com os ARNs do output acima.

Crie os environments `dev`, `hom` e `prod`; configure *Required reviewers* para
aprovar o acesso AWS nos três. Use as branches `develop`, `homolog` e `main`;
`main` é produção.

### 3. Usar
Abra um PR para `develop` e aprove o job do environment para executar o plano.
O plano não cria recursos. O merge dispara o `apply`, que pode criar recursos
cobrados; a execução também aguarda aprovação do environment. Promova o código
para `homolog` e depois `main` para os demais ambientes.

## O "link de acesso" de cada ambiente

É o **portal do IAM Identity Center** — uma URL única
(`https://<seu-subdominio>.awsapps.com/start`). O usuário loga uma vez e vê ali os
cards de DEV/HOM/PROD conforme os grupos a que pertence. A URL fica em
Identity Center → Settings; você pode personalizar o subdomínio.

Para adicionar pessoas: crie o usuário no Identity Center e coloque no grupo certo
(`Devs`, `QA`, `Admins`) — o acesso aos ambientes segue automaticamente as
atribuições definidas em `foundation/identity-center.tf`.
