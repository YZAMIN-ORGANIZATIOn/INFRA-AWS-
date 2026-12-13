##############################################################################
# Data Mesh — base do ambiente (expansível)
#
# Camadas:
#   S3 lake     bronze / silver / gold / products
#   Glue        um database por ambiente; tabelas = local.data_products
#   Athena      workgroup com bucket de resultados (obrigatório no console)
#   Lake Formation  registra o lake e mantém acesso IAM (híbrido) para
#                   o time usar Glue/Athena sem grant manual no primeiro uso
#
# Novo produto / saida:     datamesh-products.tf (local.mesh_pipelines).
# Novo projeto Glue:        datamesh-glue-jobs.tf + scripts/<projeto>/.
# Novo projeto Lambda:      datamesh-lambdas.tf + lambdas/<projeto>/.
# Novo projeto Step Functions: datamesh-stepfunctions.tf + stepfunctions/<projeto>/.
##############################################################################

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_iam_session_context" "current" {
  arn = data.aws_caller_identity.current.arn
}

locals {
  datamesh_name   = "datamesh-${var.environment}"
  lake_bucket     = "sss-datamesh-${var.environment}-${data.aws_caller_identity.current.account_id}"
  athena_bucket   = "sss-datamesh-athena-${var.environment}-${data.aws_caller_identity.current.account_id}"
  layers          = ["bronze", "silver", "gold", "products"]
  deploy_role_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/github-actions-deploy"
  glue_role_arn   = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${local.datamesh_name}-glue"

  glue_formats = {
    parquet = {
      classification = "parquet"
      input_format   = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
      output_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"
      serde          = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
      extra_params   = {}
    }
    csv = {
      classification = "csv"
      input_format   = "org.apache.hadoop.mapred.TextInputFormat"
      output_format  = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"
      serde          = "org.apache.hadoop.hive.serde2.OpenCSVSerde"
      extra_params = {
        "skip.header.line.count" = "1"
        separatorChar            = ","
      }
    }
  }
}
