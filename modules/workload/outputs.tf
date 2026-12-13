output "vpc_id" {
  value = aws_vpc.this.id
}

output "public_subnet_ids" {
  value = [for s in aws_subnet.public : s.id]
}

output "datamesh_database" {
  value = aws_glue_catalog_database.datamesh.name
}

output "datamesh_tables" {
  value = { for k, t in aws_glue_catalog_table.product : k => t.name }
}

output "datamesh_bucket" {
  value = aws_s3_bucket.datamesh.bucket
}

output "athena_workgroup" {
  value       = aws_athena_workgroup.datamesh.name
  description = "Selecione este workgroup no Athena (já tem output location)."
}

output "athena_results_bucket" {
  value = aws_s3_bucket.athena_results.bucket
}

output "glue_projection_jobs" {
  description = "Jobs Glue das saidas do mesh. Rodar no console ou CLI; o Apply nao dispara o job."
  value       = { for k, j in aws_glue_job.pipeline : k => j.name }
}

output "glue_role_arn" {
  value = aws_iam_role.glue.arn
}

output "step_functions" {
  description = "State machines por projeto. Rodar no console ou CLI; o Apply nao dispara execucao."
  value       = { for k, s in aws_sfn_state_machine.project : k => s.arn }
}

output "step_functions_role_arn" {
  value = aws_iam_role.sfn.arn
}

output "lambda_functions" {
  description = "Lambdas por projeto (ingest e enrich). O Apply nao dispara; a Step Function orquestra."
  value       = { for k, f in aws_lambda_function.project : k => f.function_name }
}

output "lambda_role_arn" {
  value = aws_iam_role.lambda.arn
}
