##############################################################################
# Catálogo do mesh — tabelas consultáveis + qual projeto Glue projeta cada
# saída. Um database Glue por ambiente; projetos Glue só separam o ETL.
#
# Como incluir um produto (vale para DEV e HOM no mesmo PR):
#   1. Copie um bloco em local.mesh_pipelines.
#   2. entrada  = tabela bronze (consulta no Athena mesmo sem job).
#   3. saidas   = projeções. Cada saida vira tabela silver/gold + 1 job.
#      glue_project = chave em datamesh-glue-jobs.tf, ou null se a saida for Lambda.
#      source       = origem (null = a entrada deste pipeline).
#      select       = colunas lidas da origem (script do glue_project).
#      columns      = schema Glue da tabela de saída.
#      CSV + OpenCSVSerDe: use string para datas (timestamp quebra no Athena).
#      args         = extras do script (--CHAVE), {} se não houver.
#   4. PR para develop → Apply na DEV → promover develop → homolog.
#
# O Apply cria tabelas e jobs. Não dispara o Glue (custa DPU).
# Nomes de tabela devem ser únicos no database do ambiente.
##############################################################################

locals {
  mesh_pipelines = {
    clientes = {
      entrada = {
        table       = "exemplo_clientes"
        description = "Clientes no bronze (consulta Athena). Projecao: projeto Glue comercial."
        layer       = "bronze"
        format      = "csv"
        seed_csv    = <<-CSV
          id,nome,criado_em
          1,Ana,2026-09-07 12:00:00
          2,Bruno,2026-09-07 13:00:00
          3,Carla,2026-09-07 14:00:00
        CSV
        columns = [
          { name = "id", type = "string" },
          { name = "nome", type = "string" },
          { name = "criado_em", type = "string" },
        ]
      }
      saidas = {
        projecao = {
          table        = "exemplo_clientes_projecao"
          description  = "Projecao simulada do projeto Glue comercial (id, nome)."
          layer        = "silver"
          format       = "parquet"
          glue_project = "comercial"
          source       = null
          select       = ["id", "nome"]
          args         = {}
          columns = [
            { name = "id", type = "string" },
            { name = "nome", type = "string" },
          ]
        }
        enriquecido = {
          table        = "exemplo_clientes_enriquecido"
          description  = "Clientes enriquecidos (Lambda comercial + Excel segmento)."
          layer        = "silver"
          format       = "csv"
          glue_project = null
          source       = null
          select       = []
          args         = {}
          columns = [
            { name = "id", type = "string" },
            { name = "nome", type = "string" },
            { name = "criado_em", type = "string" },
            { name = "segmento", type = "string" },
          ]
        }
      }
    }

    pedidos = {
      entrada = {
        table       = "exemplo_pedidos"
        description = "Pedidos no bronze (consulta Athena). Projecao: projeto Glue vendas."
        layer       = "bronze"
        format      = "csv"
        seed_csv    = <<-CSV
          id,cliente_id,valor,criado_em
          101,1,150.50,2026-09-07 12:00:00
          102,2,89.90,2026-09-07 13:00:00
          103,1,40.00,2026-09-07 14:00:00
        CSV
        columns = [
          { name = "id", type = "string" },
          { name = "cliente_id", type = "string" },
          { name = "valor", type = "double" },
          { name = "criado_em", type = "string" },
        ]
      }
      saidas = {
        projecao = {
          table        = "exemplo_pedidos_projecao"
          description  = "Projecao simulada do projeto Glue vendas (id, cliente_id, valor)."
          layer        = "silver"
          format       = "parquet"
          glue_project = "vendas"
          source       = null
          select       = ["id", "cliente_id", "valor"]
          args         = {}
          columns = [
            { name = "id", type = "string" },
            { name = "cliente_id", type = "string" },
            { name = "valor", type = "double" },
          ]
        }
        enriquecido = {
          table        = "exemplo_pedidos_enriquecido"
          description  = "Pedidos enriquecidos (Lambda vendas + Excel canal)."
          layer        = "silver"
          format       = "csv"
          glue_project = null
          source       = null
          select       = []
          args         = {}
          columns = [
            { name = "id", type = "string" },
            { name = "cliente_id", type = "string" },
            { name = "valor", type = "double" },
            { name = "criado_em", type = "string" },
            { name = "canal", type = "string" },
          ]
        }
      }
    }
  }

  data_products = merge(
    {
      for _pid, p in local.mesh_pipelines : p.entrada.table => {
        description = p.entrada.description
        layer       = p.entrada.layer
        format      = p.entrada.format
        seed_csv    = try(p.entrada.seed_csv, null)
        columns     = p.entrada.columns
      }
    },
    merge([
      for _pid, p in local.mesh_pipelines : {
        for _sid, s in p.saidas : s.table => {
          description = s.description
          layer       = s.layer
          format      = s.format
          seed_csv    = null
          columns     = s.columns
        }
      }
    ]...),
    var.data_products,
  )

  projections = merge(
    merge([
      for pid, p in local.mesh_pipelines : {
        for sid, s in p.saidas : "${pid}-${sid}" => {
          glue_project = s.glue_project
          source_table = coalesce(s.source, p.entrada.table)
          target_table = s.table
          columns      = s.select
          args         = s.args
        } if s.glue_project != null
      }
    ]...),
    var.projections,
  )
}
