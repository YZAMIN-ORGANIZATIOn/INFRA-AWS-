# Replicar o Data Mesh para outra empresa

Como levar **esta arquitetura** (org AWS, contas DEV/HOM, Identity Center, pipeline GitOps, lake, Glue, Lambda, Step Functions) para **outra empresa**, sem misturar contas, state nem SSO com a operação atual.

Uma empresa = **uma Organization AWS + um repositório GitHub**. O módulo `modules/workload/` é o molde; o que muda é fundação, nomes e catálogo.

Teste sempre em DEV da empresa nova antes de promover para HOM.

---

## 1. O que reaproveita e o que não

### Reaproveita (código)

- `modules/workload/` — lake S3, Glue, Athena, Lake Formation, projetos Glue/Lambda/SFN
- `modules/github-oidc/` — role de deploy
- `foundation/` — Organizations, contas, SSO, OIDC (com tfvars novos)
- `environments/{dev,hom}/` — pastas finas que chamam o mesmo módulo
- `.github/workflows/` — Plan no PR, Apply no merge (`develop` → DEV, `homolog` → HOM)
- Padrão de projetos: uma pasta por domínio (`scripts/`, `lambdas/`, `stepfunctions/`)

### Não copia (dados e identidade desta operação)

| Não levar | Por quê |
|-----------|---------|
| `foundation/terraform.tfstate` e `environments/*/.terraform/` | State aponta para **estas** contas |
| Access keys / secrets colados em chat ou `.env` | Risco; cada empresa tem as suas |
| Account IDs (`666426926406`, `334116998011`, management `638846893127`) | Contas da Santos Software |
| Buckets `sss-datamesh-*` já criados | Nome S3 é global; além disso são desta org |
| Users e portal Identity Center (`d-90667c738a.awsapps.com`) | SSO desta org |
| Variables `AWS_ROLE_*` do repo `PROJETO-INFRA-DATAMESH` | Roles desta org |

E-mail de **criação de conta AWS** precisa ser **único no mundo**. Não reutilize endereços de outra organização; use placeholders como `aws-dev@example.com` e `aws-hom@example.com` apenas nos exemplos.

---

## 2. Dois jeitos de “replicar”

| Objetivo | O que fazer |
|----------|-------------|
| Novo **domínio** na mesma empresa (ex.: fiscal, RH) | Não crie org nova. Acrescente projeto em `datamesh-products.tf`, `datamesh-glue-jobs.tf`, `lambdas/<projeto>/`, `stepfunctions/<projeto>/`. Ver [datamesh-para-devs.md](datamesh-para-devs.md). |
| **Outra empresa / outro cliente** | Siga este documento do passo 3 em diante. |

---

## 3. Pré-requisitos na empresa nova

1. Conta AWS que será a **management** (root da Organization), ou org já existente em que você possa criar contas-membro.
2. Região alinhada ao molde: **`us-east-1`** (Norte da Virgínia). Mudar de região implica backends, Identity Center e todos os resources.
3. Terraform **≥ 1.10** no laptop (workload usa `use_lockfile`).
4. AWS CLI com perfil na management (usuário IAM admin ou SSO).
5. Organização GitHub e um **repositório privado** onde o Actions vai rodar (não um fork pessoal — o OIDC confia no `github_org`/`github_repo`).
6. E-mails **novos** para as contas DEV e HOM (e PROD, se for criar).
7. No console da management: **IAM Identity Center → Enable** (o Terraform não cria a instância). Região do IAM Identity Center = **`us-east-1`**.

---

## 4. Passos (ordem)

### Passo 1 — Repositório

1. Crie o repo privado, por exemplo `empresa-xyz/infra-datamesh`.
2. Copie o código **sem** `.terraform/`, `*.tfstate`, `.build/`.
3. Crie as branches `develop` e `homolog` (e `main` só se houver prod).
4. Em Settings → Environments, crie `dev` e `hom`.

### Passo 2 — Substituir identidade desta empresa

Edite **antes** de qualquer Apply na org nova.

#### `foundation/terraform.tfvars`

```hcl
region      = "us-east-1"
github_org  = "ORG-DA-EMPRESA"          # igual ao GitHub, inclusive maiúsculas
github_repo = "NOME-DO-REPO"

environments = {
  dev = {
    account_name = "empresa-xyz-dev"
    email        = "aws-dev@empresa-xyz.com"   # único na AWS
    branch       = "develop"
  }
  hom = {
    account_name = "empresa-xyz-hom"
    email        = "aws-hom@empresa-xyz.com"
    branch       = "homolog"
  }
}
```

#### Prefixos S3 (`sss-` é desta operação)

Hoje o lake e o tfstate usam `sss-datamesh-...` (nome **global**):

- `modules/workload/datamesh.tf` — `lake_bucket` e `athena_bucket`
- `foundation/state-buckets.tf` — `sss-datamesh-tfstate-<account_id>`

Troque `sss` por um prefixo curto da empresa (3–8 letras, só `[a-z0-9-]`), **antes** do primeiro Apply. Se o bucket já existir no mundo, o Apply falha.

#### Identity Center (`foundation/users.tf`)

- `family_name = "santos"` — mude para o nome da empresa.
- Os logins do portal nascem dos e-mails em `environments` no tfvars. Ajuste grupos depois (`Devs`, `QA`, `Admins`) em `identity-center.tf` se o time for diferente.

#### Documentação

Atualize [datamesh-para-devs.md](datamesh-para-devs.md) e este guia: account IDs, portal, buckets. Não deixe IDs da Santos Software.

### Passo 3 — Fundação (management)

No perfil da **management**:

```bash
export AWS_PROFILE=management   # ou o perfil da empresa nova
cd foundation
terraform init                  # 1º apply: state LOCAL (versions.tf)
terraform plan
terraform apply
terraform output github_deploy_role_arns
```

Isso cria:

- Organization + OU Workloads
- Contas DEV e HOM
- Permission sets, grupos, usuários do portal
- Role `github-actions-deploy` em cada conta-membro (OIDC)
- Buckets `…-tfstate-<account_id>` **dentro** de DEV e HOM

**Anote:**

| Item | Onde ver |
|------|----------|
| Account ID DEV / HOM | Console Organizations ou output Terraform |
| Portal SSO | Identity Center → Settings → URL `https://d-xxxx.awsapps.com/start` |
| `AWS_ROLE_DEV` / `AWS_ROLE_HOM` | `terraform output github_deploy_role_arns` |
| Bucket tfstate DEV | `sss-<prefix>-tfstate-<ID_DEV>` (ou o prefixo que você definiu) |
| Bucket tfstate HOM | idem com ID HOM |

Não apague o `foundation/terraform.tfstate` local até migrar o backend S3 (hoje o backend da foundation está comentado).

### Passo 4 — Backends do workload

Em `environments/dev/versions.tf` e `environments/hom/versions.tf`, troque o `bucket` pelos tfstate **novos** e `region = "us-east-1"`.

Exemplo DEV (IDs fictícios):

```hcl
backend "s3" {
  bucket       = "xyz-datamesh-tfstate-111122223333"
  key          = "workload/terraform.tfstate"
  region       = "us-east-1"
  encrypt      = true
  use_lockfile = true
}
```

Não use os buckets `sss-datamesh-tfstate-666426926406` / `334116998011`.

`environments/dev/terraform.tfvars` e `hom/terraform.tfvars`: CIDRs (não se sobreponham se no futuro houver peering; para contas isoladas, `10.10.0.0/16` e `10.20.0.0/16` continuam válidos).

### Passo 5 — GitHub Actions (OIDC)

No repo **da org da empresa nova**:

```bash
gh variable set AWS_ROLE_DEV --repo ORG/REPO --body "arn:aws:iam::CONTA_DEV:role/github-actions-deploy"
gh variable set AWS_ROLE_HOM --repo ORG/REPO --body "arn:aws:iam::CONTA_HOM:role/github-actions-deploy"
```

`github_org` e `github_repo` no tfvars da foundation têm de ser **iguais** a esse repo (incluindo maiúsculas).

A trust em `modules/github-oidc/main.tf` já aceita:

- clássico: `repo:ORG/REPO:environment:dev`
- GitHub 2025+: `repo:ORG@ORG_ID/REPO@REPO_ID:environment:dev`

Se `AssumeRoleWithWebIdentity` falhar, siga [pipeline-github-actions.md](pipeline-github-actions.md) (OIDC, `use_lockfile`, workgroup Athena `primary`).

Terraform nos workflows: **1.11.x** (ou ≥ 1.10). Região dos steps AWS: **`us-east-1`**.

### Passo 6 — Primeiro Apply do mesh (DEV)

1. PR para `develop` (mesmo que só mude tfvars/prefixo).
2. Workflow **Plan** na conta DEV nova — conferir que **não** aponta para account IDs antigos.
3. Merge → **Apply** cria lake, Glue `datamesh_dev`, Athena `datamesh-dev`, Lambdas, Step Functions, jobs Glue.
4. Portal SSO → card da conta DEV → role PowerUser → região **N. Virginia**.
5. Athena: workgroup **`datamesh-dev`** (nunca `primary`).
6. Validar bronze (seed). Rodar `datamesh-dev-sfn-comercial` só se quiser gastar Lambda + DPU do Glue.

O Apply **não** dispara Glue/Lambda/SFN.

### Passo 7 — HOM

Só depois da DEV ok: PR `develop` → `homolog` → merge → Apply na conta HOM. Workgroup `datamesh-hom`.

### Passo 8 — Catálogo e times da empresa nova

1. Substitua `exemplo_clientes` / `exemplo_pedidos` em `datamesh-products.tf` pelos produtos reais (ou deixe os exemplos até o primeiro workshop).
2. Novos domínios: copie `lambdas/comercial/`, `scripts/comercial/`, `stepfunctions/comercial/` e registre o mesmo nome em `lambda_projects`, `glue_projects`, `step_projects`.
3. Crie usuários no Identity Center e coloque em **Devs** / **QA** / **Admins**.
4. CSV no Athena: colunas de data como `string` (OpenCSVSerDe não aceita `timestamp` textual). Parquet pode usar `timestamp`.
5. Rotacione qualquer chave da empresa antiga que tenha sido usada neste laptop/CI.

---

## 5. Checklist de arquivos

| Arquivo | Empresa nova |
|---------|----------------|
| `foundation/terraform.tfvars` | org, repo, e-mails, nomes de conta |
| `foundation/users.tf` | family_name, se quiser |
| `foundation/state-buckets.tf` | prefixo do bucket de state |
| `modules/workload/datamesh.tf` | prefixo lake / Athena |
| `environments/dev/versions.tf` | bucket tfstate DEV **depois** do foundation apply |
| `environments/hom/versions.tf` | bucket tfstate HOM |
| `environments/*/terraform.tfvars` | CIDR |
| GitHub variables | `AWS_ROLE_DEV`, `AWS_ROLE_HOM` |
| `doc/datamesh-para-devs.md` | portal, contas, buckets |

---

## 6. Mapa do que sobe em cada conta (depois do Apply)

Igual ao molde, com o prefixo da empresa:

```
s3://<prefix>-datamesh-<env>-<account_id>/
  bronze/ silver/ gold/ products/
  jobs/<projeto>/          # Glue
  origin/<projeto>/        # CSV + Excel das Lambdas
  jobs/                    # (scripts Glue)

s3://<prefix>-datamesh-athena-<env>-<account_id>/results/
```

| Peça | Nome típico (DEV) |
|------|-------------------|
| Database Glue | `datamesh_dev` |
| Workgroup Athena | `datamesh-dev` |
| Role Glue / Lambda / SFN | `datamesh-dev-glue`, `datamesh-dev-lambda`, `datamesh-dev-sfn` |
| Projetos exemplo | `comercial`, `vendas` |

---

## 7. Validação mínima na empresa nova

1. Portal SSO abre e mostra o card DEV.
2. Athena `datamesh-dev`: `SHOW TABLES IN datamesh_dev;`
3. `SELECT * FROM datamesh_dev.exemplo_clientes LIMIT 5;` (seed bronze).
4. (Opcional) Step Function `datamesh-dev-sfn-comercial`, nome `teste-comercial-1`, input `{}` — depois `exemplo_clientes_enriquecido`.
5. Plan/Apply de um no-op PR não tenta destruir o lake.

---

## 8. Falhas frequentes (já vistas neste projeto)

| Sintoma | Causa típica na empresa nova |
|---------|------------------------------|
| OIDC `token could not be validated` | Foundation ainda não criou a role, ou `github_org`/`repo` ≠ repo do Actions |
| `Not authorized to sts:AssumeRoleWithWebIdentity` | Trust sem formato `repo:ORG@ID/REPO@ID` (já está no módulo; reaplique a foundation) |
| Terraform `use_lockfile` | CLI/Actions < 1.10 |
| Athena *No output location* | Workgroup `primary` em vez de `datamesh-dev` |
| Athena BAD_DATA em `criado_em` | Coluna `timestamp` em tabela CSV — use `string` |
| Bucket AlreadyExists | Prefixo S3 `sss-` (ou o novo) já usado no mundo |

Detalhe de pipeline: [pipeline-github-actions.md](pipeline-github-actions.md).

---

## 9. Prod vs só DEV/HOM

Este molde **não exige PROD**. A pasta `environments/prod/` existe, mas a operação atual não tem conta prod no tfvars. Para a empresa nova:

- Sem prod: não coloque `prod` em `foundation/terraform.tfvars` nem variable `AWS_ROLE_PROD`.
- Com prod: e-mail novo, conta, backend, environment GitHub com *Required reviewers*, branch `main`.

---

## 10. Ordem curta

1. Management + Identity Center Enable (`us-east-1`)
2. Repo + branches + environments `dev`/`hom`
3. tfvars, prefixo S3, e-mails únicos
4. `foundation apply` + anotar IDs e ARNs
5. `versions.tf` dos environments com tfstate novos
6. `AWS_ROLE_DEV` / `AWS_ROLE_HOM` no GitHub
7. PR → `develop` → Apply DEV → validar Athena
8. `develop` → `homolog`
9. Trocar catálogo de exemplo pelos produtos da empresa
10. Usuários SSO do time da empresa
