resource "aws_athena_workgroup" "datamesh" {
  name        = local.datamesh_name
  description = "Workgroup do Data Mesh. Use este workgroup no console (output location já definido)."
  state       = "ENABLED"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = false

    result_configuration {
      output_location = "s3://${aws_s3_bucket.athena_results.bucket}/results/"
      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
  }

  tags = local.common_tags
}
