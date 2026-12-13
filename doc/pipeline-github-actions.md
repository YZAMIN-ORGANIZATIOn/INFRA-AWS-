# Pipeline GitHub Actions — problemas encontrados e correção

Registro do que quebrou na primeira configuração (org `solutions-santos-software`, repo `PROJETO-INFRA-DATAMESH`, contas DEV/HOM) e como corrigir se voltar a acontecer.

Teste **sempre em `develop` (DEV)** antes de promover para `homolog` (HOM).

```
PR → develop  = Terraform Plan  (conta DEV)
push develop  = Terraform Apply (conta DEV)
PR → homolog  = Plan na HOM
push homolog  = Apply na HOM
```

---

## 1. `Could not assume role with OIDC: The web identity token provided could not be validated`

**Quando:** step `Autenticar na AWS (OIDC)`.

**Causa:** a role `github-actions-deploy` (e o provedor OIDC) **ainda não existiam** na conta DEV/HOM. As variáveis `AWS_ROLE_DEV` / `AWS_ROLE_HOM` apontavam para ARNs corretos, mas o Terraform da fundação ainda não tinha criado as roles.

**Correção:**

1. Conferir `foundation/terraform.tfvars`: `github_org` e `github_repo` **iguais** ao repositório onde o Actions roda (incluindo maiúsculas).
2. Garantir providers `aws.dev` / `aws.hom` e os módulos em `foundation/github-oidc.tf`.
3. Na conta **management**:

```bash
export AWS_PROFILE=management
cd foundation
terraform apply
terraform output github_deploy_role_arns
```

4. Conferir as Variables no **repo da organização** (não no fork pessoal):

```bash
gh variable list --repo solutions-santos-software/PROJETO-INFRA-DATAMESH
```

`AWS_ROLE_DEV` e `AWS_ROLE_HOM` devem ser exatamente os ARNs do output.

---

## 2. `Not authorized to perform sts:AssumeRoleWithWebIdentity`

**Quando:** o OIDC já existe; o Actions tenta assumir a role e a AWS recusa.

**Causa:** o GitHub (2025+) manda o claim `sub` com IDs imutáveis:

```
repo:ORG@ORG_ID/REPO@REPO_ID:environment:dev
```

Exemplo real deste projeto:

```
repo:solutions-santos-software@230480400/PROJETO-INFRA-DATAMESH@1358408109:...
```

A trust policy antiga só aceitava `repo:ORG/REPO:...` (sem `@ID`). O token não batia.

O job também usa `environment: dev` / `hom`, então o `sub` pode ser `:environment:dev` e não só `:ref:refs/heads/develop`.

**Correção:** em `modules/github-oidc/main.tf` a `StringLike` do `sub` precisa cobrir formato clássico **e** imutável, mais branch, environment e PR:

```hcl
"token.actions.githubusercontent.com:sub" = [
  "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/${var.branch}",
  "repo:${var.github_org}/${var.github_repo}:environment:${var.github_environment}",
  "repo:${var.github_org}/${var.github_repo}:pull_request",
  "repo:${var.github_org}@*/${var.github_repo}@*:ref:refs/heads/${var.branch}",
  "repo:${var.github_org}@*/${var.github_repo}@*:environment:${var.github_environment}",
  "repo:${var.github_org}@*/${var.github_repo}@*:pull_request",
]
```

Depois:

```bash
cd foundation
terraform apply
```

Isso atualiza a trust policy **na AWS**. Não precisa de push para o OIDC passar; re-rode o job falho.

Para ver o prefixo que o GitHub usa hoje:

```bash
gh api repos/OWNER/REPO/actions/oidc/customization/sub
```

Campo `sub_claim_prefix` (ex.: `repo:org@ID/repo@ID`).

**Outra causa comum:** Actions configurado no repo **pessoal** (`welligtoncos/...`) e OIDC amarrado à **org**. Variables, environments e push têm que ser no mesmo repo do `tfvars`.

---

## 3. `An argument named "use_lockfile" is not expected here`

**Quando:** `terraform init` em `environments/dev` ou `environments/hom`.

**Causa:** `use_lockfile` no backend S3 existe só a partir do **Terraform 1.10**. O workflow estava em **1.9.5**.

**Correção:** em `.github/workflows/apply.yml` e `plan.yml`:

```yaml
- uses: hashicorp/setup-terraform@v3
  with:
    terraform_version: 1.11.0
```

E `required_version = ">= 1.10"` nos `environments/*/versions.tf`.

Re-run de um job **antigo não resolve**: ele usa o commit velho. É preciso **push** com o YAML novo.

---

## 4. Bucket `REPLACE-empresa-tfstate-*` does not exist

**Quando:** `terraform init` (local ou no Actions).

**Causa:** o backend S3 precisa existir **antes** do `init`. Placeholder no `versions.tf` não cria o bucket.

**Correção neste projeto:** buckets criados pela fundação **dentro de cada conta-membro**:

| Ambiente | Bucket | Região |
|----------|--------|--------|
| DEV | `sss-datamesh-tfstate-666426926406` | `us-east-1` |
| HOM | `sss-datamesh-tfstate-334116998011` | `us-east-1` |

Nomes em `environments/dev/versions.tf` e `environments/hom/versions.tf`. Código em `foundation/state-buckets.tf`.

A região do backend, do `provider` e do step `aws-region` do workflow **têm que ser a mesma** (`us-east-1` aqui). AZs no `terraform.tfvars` do workload também (`us-east-1a`, `us-east-1b`).

---

## 5. Aviso `Node 20 is being deprecated` / Node 24

**Não é a causa da falha.** O runner força Node 24; `actions/checkout@v4`, `configure-aws-credentials@v4` e `setup-terraform@v3` ainda declaram Node 20. Pode ignorar até as actions publicarem versão com Node 24.

---

## 6. Variáveis e environments no GitHub (org)

No repo **da organização**:

```bash
gh variable set AWS_ROLE_DEV --repo solutions-santos-software/PROJETO-INFRA-DATAMESH --body "arn:aws:iam::CONTA_DEV:role/github-actions-deploy"
gh variable set AWS_ROLE_HOM --repo solutions-santos-software/PROJETO-INFRA-DATAMESH --body "arn:aws:iam::CONTA_HOM:role/github-actions-deploy"
gh api --method PUT repos/solutions-santos-software/PROJETO-INFRA-DATAMESH/environments/dev
gh api --method PUT repos/solutions-santos-software/PROJETO-INFRA-DATAMESH/environments/hom
```

Listar environments (a API devolve objeto, não array):

```bash
gh api repos/solutions-santos-software/PROJETO-INFRA-DATAMESH/environments --jq '.environments[].name'
```

`origin` tem que apontar para a org:

```bash
git remote set-url origin https://github.com/solutions-santos-software/PROJETO-INFRA-DATAMESH.git
```

---

## Como re-testar

```bash
# Apply DEV (push em develop)
git checkout develop
git push origin develop
gh run watch --repo solutions-santos-software/PROJETO-INFRA-DATAMESH

# Plan DEV (PR para develop)
git checkout -b teste-pipeline
git push -u origin teste-pipeline
gh pr create --base develop --title "test pipeline" --body "plan na DEV"
```

Só depois: PR `develop` → `homolog`.

---

## Ordem de diagnóstico (OIDC → init → apply)

1. Step **Autenticar na AWS** falhou → problemas 1 ou 2.
2. Step **Terraform Apply/Plan** no `init` → problemas 3 ou 4.
3. `init` ok e `apply` falha em recurso → VPC/AZ/região ou código do `modules/workload`.
