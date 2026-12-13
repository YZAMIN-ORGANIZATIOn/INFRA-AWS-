# Data Mesh — acesso do time e novas tabelas

Como o **dev** entra na AWS, consulta o catálogo e inclui um produto de dados novo. Infra sobe só via pipeline (`develop` → DEV, `homolog` → HOM). Não crie tabela no console.

Região: **`us-east-1`** (Norte da Virgínia). Portal:  

---

## 1. Entrar

1. Abra o portal (e-mail + senha do Identity Center; MFA se estiver ativo).
2. Escolha o card da conta:

| Quem | Grupo | Conta | O que pode |
|------|--------|--------|------------|
| Dev | **Devs** | `solutions-santos-software-dev` | PowerUser (criar/consultar em DEV) |
| Dev | **Devs** | `solutions-santos-software-hom` | ReadOnly (só ver HOM) |
| QA | **QA** | HOM | PowerUser em HOM |

3. Role **PowerUser** (DEV) ou **ReadOnly** (HOM).
4. Confira a região no canto superior direito: **N. Virginia (`us-east-1`)**.

Não use o IAM clássico da conta management nem o workgroup Athena `primary`.

---

## 2. O que existe em cada ambiente

Depois do Apply do mesh (merge do PR na branch do ambiente):

| | DEV | HOM |
|--|-----|-----|
| Database Glue | `datamesh_dev` | `datamesh_hom` |
| Workgroup Athena | **`datamesh-dev`** | **`datamesh-hom`** |
| Lake (dados) | `s3://sss-datamesh-dev-666426926406/` | `s3://sss-datamesh-hom-334116998011/` |
| Resultados Athena | `s3://sss-datamesh-athena-dev-666426926406/results/` | equivalente `...-hom-...` |
| Camadas no lake | `bronze/` `silver/` `gold/` `products/` | iguais |

Tabelas de exemplo (bronze já tem seed; silver da projeção/enriquecimento fica vazio até a Step Function ou o job Glue):

| Projeto | Entrada (bronze) | Enriquecido (Lambda + Excel) | Projeção Glue |
|---------|------------------|------------------------------|---------------|
| `comercial` | `exemplo_clientes` | `exemplo_clientes_enriquecido` (`segmento`) | `exemplo_clientes_projecao` |
| `vendas` | `exemplo_pedidos` | `exemplo_pedidos_enriquecido` (`canal`) | `exemplo_pedidos_projecao` |

---

## 3. Camadas e fluxo do mesh

As camadas são **pastas no mesmo bucket do lake**, não contas nem databases separados. Há **um** database Glue por ambiente (`datamesh_dev` / `datamesh_hom`); bronze/silver/gold/products só organizam o S3.

```
s3://sss-datamesh-<env>-<account_id>/
  bronze/      ← bruto (chegou assim)
  silver/      ← tratado / projetado
  gold/        ← agregado, pronto para BI
  products/    ← produto publicado para outros times
  jobs/        ← scripts Glue por projeto (jobs/comercial/, jobs/vendas/)
  origin/      ← CSV e Excel de ingestao Lambda (origin/<projeto>/)
```

Cada tabela fica em `{camada}/{nome_da_tabela}/`. O campo `layer` no catálogo (`datamesh-products.tf`) escolhe a pasta.

| Camada | Papel | Neste projeto |
|--------|--------|----------------|
| **bronze** | Espelho da origem, pouco ou nenhum tratamento | `exemplo_clientes`, `exemplo_pedidos` (CSV com seed; consulta Athena) |
| **silver** | Limpeza, tipos, **projeção** e enriquecimento | projeções Glue + `exemplo_clientes_enriquecido` / `exemplo_pedidos_enriquecido` (Lambda + Excel) |
| **gold** | Métricas, joins, visão de negócio | vazia (pronta para expandir) |
| **products** | O que outros times consomem | vazia (pronta para expandir) |

O mesh é **um** catálogo. Glue, Lambda e Step Functions separam o ETL por **projeto** (`comercial` / `vendas`).

```
origin CSV + Excel lookup.xlsx
        │
        │  Lambda ingest
        ▼
     bronze (Athena)
        │
        │  Lambda enrich (Athena + Excel)
        ▼
     *_enriquecido (silver CSV)
        │
        │  Glue projetar (colunas)
        ▼
     *_projecao (silver Parquet)
```

No catálogo as tabelas aparecem no mesmo database; a camada está no **caminho S3** e no parâmetro `mesh_layer`.

```
datamesh_dev
  ├── exemplo_clientes                 → s3://.../bronze/exemplo_clientes/
  ├── exemplo_clientes_enriquecido     → s3://.../silver/exemplo_clientes_enriquecido/
  ├── exemplo_clientes_projecao        → s3://.../silver/exemplo_clientes_projecao/
  ├── exemplo_pedidos                  → s3://.../bronze/exemplo_pedidos/
  ├── exemplo_pedidos_enriquecido      → s3://.../silver/exemplo_pedidos_enriquecido/
  └── exemplo_pedidos_projecao         → s3://.../silver/exemplo_pedidos_projecao/
```

Athena, Glue e Lake Formation leem esse catálogo. O bucket `sss-datamesh-athena-*` **não** é camada: só resultado de query.

---

## 4. Consultar (Athena)

O erro *No output location provided* aparece se o workgroup for o **`primary`**. Sempre troque:

1. Console → **Athena** → **Query editor**.
2. Canto superior direito → workgroup → **`datamesh-dev`** (ou `datamesh-hom`).
3. Database no painel esquerdo: `datamesh_dev`.
4. Exemplo:

```sql
SHOW TABLES IN datamesh_dev;

DESCRIBE datamesh_dev.exemplo_clientes;

SELECT * FROM datamesh_dev.exemplo_clientes LIMIT 10;
SELECT * FROM datamesh_dev.exemplo_pedidos LIMIT 10;

-- Depois de rodar o job Glue do projeto correspondente:
SELECT * FROM datamesh_dev.exemplo_clientes_projecao LIMIT 10;
SELECT * FROM datamesh_dev.exemplo_pedidos_projecao LIMIT 10;
```

As entradas (`exemplo_clientes`, `exemplo_pedidos`) têm seed CSV e já respondem no Athena. As projeções ficam vazias até o job do projeto Glue gravar Parquet.

**Glue:** Data Catalog → Databases → `datamesh_dev` → Tables.  
**Lake Formation:** Data catalog → o mesmo database (modo híbrido: IAM do PowerUser vale; o lake S3 já está registrado).

---

## 5. Projetos Glue (projeções segregadas)

O Apply **cria** os jobs; **não executa** (custa DPU).

Consulta (Athena) e ETL (Glue) não são a mesma coisa:

- **Um** database `datamesh_dev` com várias tabelas consultáveis
- **Dois** projetos Glue, cada um dono da sua projeção

Cada projeto Glue tem **pasta e script próprios** (não compartilham código). O Apply sobe todos os `.py` da pasta.

| Projeto | Script no repo | Script no lake | Job (DEV) |
|---------|----------------|----------------|-----------|
| `comercial` | `modules/workload/scripts/comercial/projetar.py` | `jobs/comercial/projetar.py` | `datamesh-dev-comercial-clientes-projecao` |
| `vendas` | `modules/workload/scripts/vendas/projetar.py` | `jobs/vendas/projetar.py` | `datamesh-dev-vendas-pedidos-projecao` |

`comercial` lê `exemplo_clientes` e grava silver `exemplo_clientes_projecao` (`id`, `nome`; `unidecode` tira acento do nome).  
`vendas` lê `exemplo_pedidos` e grava silver `exemplo_pedidos_projecao` (`id`, `cliente_id`, `valor`; log com `simplejson`).

Bibliotecas pip são **por projeto** (`python_modules` em `datamesh-glue-jobs.tf` → `--additional-python-modules`). Comercial não instala `simplejson`; vendas não instala `unidecode`.

| Projeto | Libs extras |
|---------|-------------|
| `comercial` | `unidecode==1.3.8` |
| `vendas` | `simplejson==3.19.2` |

Para incluir outra lib só num Glue, acrescente o pacote na lista `python_modules` daquele projeto e o `import` no `.py` da pasta dele.

Suporte: altere só a pasta do projeto com problema. Em HOM os nomes trocam `dev` por `hom`.

### Rodar um job

1. Portal → DEV → `us-east-1` → **Glue** → **ETL jobs** → filtre pelo prefixo `datamesh-dev-comercial-` ou `datamesh-dev-vendas-`
2. **Run job** → esperar Succeeded (2–5 min na primeira vez)
3. Athena workgroup `datamesh-dev`:

```sql
SELECT * FROM datamesh_dev.exemplo_clientes;
SELECT id, nome FROM datamesh_dev.exemplo_clientes_projecao;

SELECT * FROM datamesh_dev.exemplo_pedidos;
SELECT * FROM datamesh_dev.exemplo_pedidos_projecao;
```

CLI (perfil da conta DEV):

```bash
aws glue start-job-run --job-name datamesh-dev-comercial-clientes-projecao --region us-east-1
aws glue start-job-run --job-name datamesh-dev-vendas-pedidos-projecao --region us-east-1
```

### Nova projeção no mesmo projeto Glue

Nova `saida` em `datamesh-products.tf` com o mesmo `glue_project`. O job continua apontando para o `projetar.py` **daquele** projeto.

### Novo projeto Glue (escalar)

1. Pasta `modules/workload/scripts/<projeto>/` com o script de entrada (copie de `comercial/` ou `vendas/` e isole a lógica)
2. Chave em `local.glue_projects` (`datamesh-glue-jobs.tf`)
3. Na saída: `glue_project = "<projeto>"`

Não reutilize o `.py` de outro projeto. Outro script no mesmo projeto (join, agregação): outro arquivo na **mesma** pasta; o Apply sobe todos os `.py` automaticamente.

Mesmo PR `develop` → `homolog`.

---

## 6. Projetos Lambda e Step Functions

Lambdas e state machines seguem o Glue: **um projeto = uma pasta**. A SFN de cada projeto faz, nesta ordem:

1. **Ingerir** — Lambda copia `origin/<projeto>/origin.csv` → bronze (`ingest.csv`)
2. **Enriquecer** — Lambda lê a tabela Athena, junta `origin/<projeto>/lookup.xlsx`, grava `*_enriquecido`
3. **Projetar** — job Glue (DPU)

| Projeto | Lambdas (DEV) | Excel lookup | Tabela enriquecida | State machine |
|---------|---------------|--------------|--------------------|---------------|
| `comercial` | `datamesh-dev-lambda-comercial-ingest` / `-enrich` | `segmento` (VIP/Standard) | `exemplo_clientes_enriquecido` | `datamesh-dev-sfn-comercial` |
| `vendas` | `datamesh-dev-lambda-vendas-ingest` / `-enrich` | `canal` (online/loja) | `exemplo_pedidos_enriquecido` | `datamesh-dev-sfn-vendas` |

Código: `modules/workload/lambdas/<projeto>/`. Origem no lake: `origin/<projeto>/origin.csv` e `lookup.xlsx`. ASL: `stepfunctions/<projeto>/orquestrar.asl.json.tftpl`.

O Apply **cria** functions e machines; **não executa**. Start execution dispara Lambda (barato) e no fim o Glue (DPU). Nome da execução: `teste-comercial-1`. Entrada: `{}`.

```sql
SELECT * FROM datamesh_dev.exemplo_clientes_enriquecido;
SELECT * FROM datamesh_dev.exemplo_pedidos_enriquecido;
```

### Novo projeto Lambda

1. Pasta `modules/workload/lambdas/<projeto>/` (copie `comercial/` ou `vendas/`)
2. `data/origin.csv` + `data/lookup.xlsx`
3. Chave em `local.lambda_projects` (`datamesh-lambdas.tf`) e tabela `*_enriquecido` em `datamesh-products.tf` (`glue_project = null`)
4. Mesmo nome em `glue_projects` e `step_projects`

Não misture a pasta de comercial com a de vendas.

---

## 7. Processar / gravar dados numa tabela existente

A tabela Glue só aponta para um prefixo. Quem processa (job, notebook, pipeline) **escreve Parquet** nesse caminho:

```
s3://sss-datamesh-<env>-<account_id>/<camada>/<nome_tabela>/
```

Exemplo DEV, tabela `exemplo_clientes`, camada `bronze`:

```
s3://sss-datamesh-dev-666426926406/bronze/exemplo_clientes/
```

Convenções:

- Respeite o `format` da tabela (CSV na entrada de exemplo, **Parquet** na saída da projeção).
- Não grave no bucket `sss-datamesh-athena-*` (só resultado de query).
- Bronze = bruto; silver = tratado; gold / products = consumo.

Depois do write, o Athena lê sem recatalogar, se o schema bater com as colunas da tabela.

---

## 8. Criar tabela / projeção nova no mesh

Não use “Create table” no Glue/Athena para o produto oficial. Isso **não replica** em HOM. O molde é `local.mesh_pipelines` em `modules/workload/datamesh-products.tf` (vale para DEV e HOM).

### Passos

1. Branch a partir de `develop`.
2. Em `datamesh-products.tf`, acrescente um pipeline (entrada + saidas) ou só uma `saida` num pipeline existente:

```hcl
vendas = {
  entrada = {
    table       = "vendas"
    description = "Vendas no bronze."
    layer       = "bronze"
    format      = "csv"
    seed_csv    = null
    columns = [
      { name = "id", type = "string" },
      { name = "valor", type = "double" },
      { name = "criado_em", type = "string" },
    ]
  }
  saidas = {
    projecao = {
      table       = "vendas_projecao"
      description = "Vendas no silver."
      layer       = "silver"
      format      = "parquet"
      glue_project = "vendas"
      source       = null
      select       = ["id", "valor"]
      args         = {}
      columns = [
        { name = "id", type = "string" },
        { name = "valor", type = "double" },
      ]
    }
  }
}
```

`layer` deve ser uma de: `bronze`, `silver`, `gold`, `products`. O S3 fica `{layer}/{nome_tabela}/`.  
`glue_project` deve existir em `datamesh-glue-jobs.tf`. `source = null` usa a entrada do pipeline.

3. PR **para `develop`** → conferir o Plan (Glue table/job novos na DEV).
4. Merge → Apply na DEV. Validar Athena workgroup `datamesh-dev`:

```sql
DESCRIBE datamesh_dev.vendas;
```

5. PR **`develop` → `homolog`** → merge → a mesma tabela em `datamesh_hom`.

Tipos Glue usuais: `string`, `int`, `bigint`, `double`, `boolean`, `timestamp`, `date`.  
Em tabela **CSV** (OpenCSVSerDe do Athena), datas vão como `string` — `timestamp` gera BAD_DATA. `timestamp` vale em Parquet.

---

## 9. Checklist do dev

- [ ] Portal → conta certa → `us-east-1`
- [ ] Athena workgroup `datamesh-dev` / `datamesh-hom` (nunca `primary`)
- [ ] Tabela/projeção nova via PR em `datamesh-products.tf`; Glue: `scripts/<projeto>/`; Lambda: `lambdas/<projeto>/`; SFN: `stepfunctions/<projeto>/`
- [ ] Dados em `s3://.../{layer}/{tabela}/` como Parquet
- [ ] DEV ok no Plan/Apply **antes** de promover para HOM

Pipeline e erros de OIDC/backend: [pipeline-github-actions.md](pipeline-github-actions.md).
