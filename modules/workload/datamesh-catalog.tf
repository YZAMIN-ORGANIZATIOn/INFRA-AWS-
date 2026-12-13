resource "aws_glue_catalog_database" "datamesh" {
  name        = "datamesh_${var.environment}"
  description = "Catálogo do Data Mesh (${var.environment}). Novas tabelas entram via datamesh-products.tf."

  depends_on = [aws_lakeformation_data_lake_settings.this]
}

resource "aws_glue_catalog_table" "product" {
  for_each = local.data_products

  name          = each.key
  database_name = aws_glue_catalog_database.datamesh.name
  table_type    = "EXTERNAL_TABLE"
  description   = each.value.description

  parameters = merge(
    local.glue_formats[each.value.format].extra_params,
    {
      classification = local.glue_formats[each.value.format].classification
      data_product   = each.key
      mesh_layer     = each.value.layer
    }
  )

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.datamesh.bucket}/${each.value.layer}/${each.key}/"
    input_format  = local.glue_formats[each.value.format].input_format
    output_format = local.glue_formats[each.value.format].output_format

    ser_de_info {
      serialization_library = local.glue_formats[each.value.format].serde
    }

    dynamic "columns" {
      for_each = each.value.columns
      content {
        name = columns.value.name
        type = columns.value.type
      }
    }
  }

  depends_on = [aws_lakeformation_resource.lake]
}

resource "aws_s3_object" "seed_csv" {
  for_each = {
    for k, v in local.data_products : k => v if try(v.seed_csv, null) != null && v.seed_csv != ""
  }

  bucket       = aws_s3_bucket.datamesh.id
  key          = "${each.value.layer}/${each.key}/seed.csv"
  content      = each.value.seed_csv
  content_type = "text/csv"
}
