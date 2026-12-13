##############################################################################
# Projetos Glue — um diretório e um script de entrada por projeto.
#
# Repo:   modules/workload/scripts/<projeto>/
# Lake:   s3://.../jobs/<projeto>/
# Job:    datamesh-<env>-<projeto>-<pipeline>-<saida>
#
# Simulação (duas projeções, prontas para escalar):
#   comercial → scripts/comercial/projetar.py → clientes
#   vendas    → scripts/vendas/projetar.py    → pedidos
#
# Novo projeto:
#   1. Pasta scripts/<projeto>/ com o .py de entrada.
#   2. Chave em local.glue_projects.
#   3. Na saida, glue_project = "<projeto>".
#
# Novo script (join, agregação, ...): outro .py na pasta do projeto.
# Bibliotecas pip: python_modules neste mapa (vão para --additional-python-modules).
# Cada projeto tem a própria lista; o Apply não dispara o job.
##############################################################################

locals {
  glue_projects = {
    comercial = {
      description       = "Dominio comercial. Projecao simulada de clientes."
      script            = "projetar.py"
      worker_type       = "G.1X"
      number_of_workers = 2
      timeout           = 15
      python_modules    = ["unidecode==1.3.8"]
    }
    vendas = {
      description       = "Dominio vendas. Projecao simulada de pedidos."
      script            = "projetar.py"
      worker_type       = "G.1X"
      number_of_workers = 2
      timeout           = 15
      python_modules    = ["simplejson==3.19.2"]
    }
  }

  glue_script_files = {
    for item in flatten([
      for project, _cfg in local.glue_projects : [
        for file in fileset("${path.module}/scripts/${project}", "**/*.py") : {
          key     = "${project}/${file}"
          project = project
          file    = file
        }
      ]
    ]) : item.key => item
  }
}

resource "aws_s3_object" "glue_script" {
  for_each = local.glue_script_files

  bucket       = aws_s3_bucket.datamesh.id
  key          = "jobs/${each.value.project}/${each.value.file}"
  source       = "${path.module}/scripts/${each.value.project}/${each.value.file}"
  etag         = filemd5("${path.module}/scripts/${each.value.project}/${each.value.file}")
  content_type = "text/x-python"
}

resource "aws_glue_job" "pipeline" {
  for_each = local.projections

  name              = "${local.datamesh_name}-${each.value.glue_project}-${each.key}"
  role_arn          = aws_iam_role.glue.arn
  glue_version      = "4.0"
  worker_type       = local.glue_projects[each.value.glue_project].worker_type
  number_of_workers = local.glue_projects[each.value.glue_project].number_of_workers
  timeout           = local.glue_projects[each.value.glue_project].timeout
  max_retries       = 0

  command {
    name            = "glueetl"
    python_version  = "3"
    script_location = "s3://${aws_s3_bucket.datamesh.bucket}/jobs/${each.value.glue_project}/${local.glue_projects[each.value.glue_project].script}"
  }

  default_arguments = merge(
    {
      "--job-language"                     = "python"
      "--enable-continuous-cloudwatch-log" = "true"
      "--job-bookmark-option"              = "job-bookmark-disable"
      "--GLUE_PROJECT"                     = each.value.glue_project
      "--DATABASE"                         = aws_glue_catalog_database.datamesh.name
      "--SOURCE_TABLE"                     = each.value.source_table
      "--TARGET_TABLE"                     = each.value.target_table
      "--TARGET_PATH"                      = "s3://${aws_s3_bucket.datamesh.bucket}/${local.data_products[each.value.target_table].layer}/${each.value.target_table}/"
      "--COLUMNS"                          = join(",", each.value.columns)
    },
    length(local.glue_projects[each.value.glue_project].python_modules) > 0 ? {
      "--additional-python-modules" = join(",", local.glue_projects[each.value.glue_project].python_modules)
    } : {},
    { for k, v in each.value.args : "--${k}" => v },
  )

  execution_property {
    max_concurrent_runs = 1
  }

  tags = merge(local.common_tags, {
    GlueProject = each.value.glue_project
    MeshSource  = each.value.source_table
    MeshTarget  = each.value.target_table
  })

  lifecycle {
    precondition {
      condition = contains(
        keys(local.glue_script_files),
        "${each.value.glue_project}/${local.glue_projects[each.value.glue_project].script}",
      )
      error_message = "Script de entrada do projeto Glue '${each.value.glue_project}' nao existe em modules/workload/scripts/${each.value.glue_project}/."
    }
  }

  depends_on = [
    aws_iam_role_policy.glue_lake,
    aws_iam_role_policy_attachment.glue_service,
    aws_lakeformation_permissions.lake_location_glue,
    aws_s3_object.glue_script,
  ]
}
