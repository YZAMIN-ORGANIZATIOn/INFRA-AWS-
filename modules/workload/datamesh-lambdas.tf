##############################################################################
# Projetos Lambda — ingestao CSV + enriquecimento Excel, um diretorio cada.
#
# Repo:   modules/workload/lambdas/<projeto>/
# Nome:   datamesh-<env>-lambda-<projeto>-ingest|enrich
# Origin: s3://.../origin/<projeto>/origin.csv e lookup.xlsx
#
# ingest  copia o CSV de origin/ para o bronze (tabela Athena).
# enrich  le a tabela Athena, junta o Excel e grava a tabela *_enriquecido.
#
# Novo projeto: copie lambdas/comercial/ ou vendas/, chave em lambda_projects
# (mesmo nome do glue_project / step_project).
# O Apply cria as functions. Nao dispara (Step Functions orquestra).
##############################################################################

locals {
  lambda_projects = {
    comercial = {
      source_table = "exemplo_clientes"
      enrich_table = "exemplo_clientes_enriquecido"
      lookup_key   = "id"
    }
    vendas = {
      source_table = "exemplo_pedidos"
      enrich_table = "exemplo_pedidos_enriquecido"
      lookup_key   = "id"
    }
  }

  lambda_functions = merge([
    for project, _cfg in local.lambda_projects : {
      for fn in ["ingest", "enrich"] : "${project}-${fn}" => {
        project = project
        fn      = fn
        handler = "${fn}.handler"
      }
    }
  ]...)
}

data "archive_file" "lambda_project" {
  for_each = local.lambda_projects

  type        = "zip"
  source_dir  = "${path.module}/lambdas/${each.key}"
  output_path = "${path.module}/.build/lambda-${each.key}.zip"
  excludes    = ["data", "data/*"]
}

resource "aws_iam_role" "lambda" {
  name = "${local.datamesh_name}-lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_mesh" {
  name = "${local.datamesh_name}-lambda-mesh"
  role = aws_iam_role.lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket"]
        Resource = [
          aws_s3_bucket.datamesh.arn,
          "${aws_s3_bucket.datamesh.arn}/*",
          aws_s3_bucket.athena_results.arn,
          "${aws_s3_bucket.athena_results.arn}/*",
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "athena:StartQueryExecution",
          "athena:GetQueryExecution",
          "athena:GetQueryResults",
          "athena:StopQueryExecution",
          "glue:GetDatabase",
          "glue:GetTable",
          "lakeformation:GetDataAccess",
        ]
        Resource = ["*"]
      },
    ]
  })
}

resource "aws_s3_object" "lambda_origin_csv" {
  for_each = local.lambda_projects

  bucket       = aws_s3_bucket.datamesh.id
  key          = "origin/${each.key}/origin.csv"
  source       = "${path.module}/lambdas/${each.key}/data/origin.csv"
  etag         = filemd5("${path.module}/lambdas/${each.key}/data/origin.csv")
  content_type = "text/csv"
}

resource "aws_s3_object" "lambda_lookup_xlsx" {
  for_each = local.lambda_projects

  bucket       = aws_s3_bucket.datamesh.id
  key          = "origin/${each.key}/lookup.xlsx"
  source       = "${path.module}/lambdas/${each.key}/data/lookup.xlsx"
  etag         = filemd5("${path.module}/lambdas/${each.key}/data/lookup.xlsx")
  content_type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
}

resource "aws_lambda_function" "project" {
  for_each = local.lambda_functions

  function_name    = "${local.datamesh_name}-lambda-${each.value.project}-${each.value.fn}"
  role             = aws_iam_role.lambda.arn
  handler          = each.value.handler
  runtime          = "python3.12"
  filename         = data.archive_file.lambda_project[each.value.project].output_path
  source_code_hash = data.archive_file.lambda_project[each.value.project].output_base64sha256
  timeout          = each.value.fn == "enrich" ? 60 : 30
  memory_size      = 256

  environment {
    variables = {
      LAMBDA_PROJECT   = each.value.project
      LAKE_BUCKET      = aws_s3_bucket.datamesh.bucket
      ORIGIN_CSV_KEY   = "origin/${each.value.project}/origin.csv"
      LOOKUP_XLSX_KEY  = "origin/${each.value.project}/lookup.xlsx"
      BRONZE_CSV_KEY   = "${local.data_products[local.lambda_projects[each.value.project].source_table].layer}/${local.lambda_projects[each.value.project].source_table}/ingest.csv"
      BRONZE_PREFIX    = "${local.data_products[local.lambda_projects[each.value.project].source_table].layer}/${local.lambda_projects[each.value.project].source_table}/"
      ENRICH_CSV_KEY   = "${local.data_products[local.lambda_projects[each.value.project].enrich_table].layer}/${local.lambda_projects[each.value.project].enrich_table}/enriched.csv"
      SOURCE_TABLE     = local.lambda_projects[each.value.project].source_table
      LOOKUP_KEY       = local.lambda_projects[each.value.project].lookup_key
      ATHENA_DATABASE  = aws_glue_catalog_database.datamesh.name
      ATHENA_WORKGROUP = aws_athena_workgroup.datamesh.name
      ATHENA_OUTPUT    = "s3://${aws_s3_bucket.athena_results.bucket}/results/lambda/${each.value.project}/"
    }
  }

  tags = merge(local.common_tags, {
    GlueProject = each.value.project
    LambdaStep  = each.value.fn
  })

  depends_on = [
    aws_iam_role_policy.lambda_mesh,
    aws_iam_role_policy_attachment.lambda_basic,
    aws_s3_object.lambda_origin_csv,
    aws_s3_object.lambda_lookup_xlsx,
  ]
}
