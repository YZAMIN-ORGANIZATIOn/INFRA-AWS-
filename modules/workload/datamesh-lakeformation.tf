# Modo híbrido: IAM (PowerUser / role de deploy) continua válido.
# O lake S3 é registrado para evoluir para grants LF / LF-Tags depois.
resource "aws_lakeformation_data_lake_settings" "this" {
  admins = distinct(compact([
    data.aws_iam_session_context.current.issuer_arn,
    local.deploy_role_arn,
  ]))

  create_database_default_permissions {
    permissions = ["ALL"]
    principal   = "IAM_ALLOWED_PRINCIPALS"
  }

  create_table_default_permissions {
    permissions = ["ALL"]
    principal   = "IAM_ALLOWED_PRINCIPALS"
  }
}

resource "aws_lakeformation_resource" "lake" {
  arn                     = aws_s3_bucket.datamesh.arn
  use_service_linked_role = true
  depends_on              = [aws_lakeformation_data_lake_settings.this]
}

resource "aws_lakeformation_permissions" "lake_location_deploy" {
  principal   = local.deploy_role_arn
  permissions = ["DATA_LOCATION_ACCESS"]

  data_location {
    arn = aws_lakeformation_resource.lake.arn
  }
}

resource "aws_lakeformation_permissions" "lake_location_glue" {
  principal   = aws_iam_role.glue.arn
  permissions = ["DATA_LOCATION_ACCESS"]

  data_location {
    arn = aws_lakeformation_resource.lake.arn
  }
}

resource "aws_lakeformation_permissions" "database_iam" {
  principal   = "IAM_ALLOWED_PRINCIPALS"
  permissions = ["ALL"]

  database {
    name = aws_glue_catalog_database.datamesh.name
  }
}

resource "aws_lakeformation_permissions" "database_glue" {
  principal   = aws_iam_role.glue.arn
  permissions = ["ALL"]

  database {
    name = aws_glue_catalog_database.datamesh.name
  }
}
