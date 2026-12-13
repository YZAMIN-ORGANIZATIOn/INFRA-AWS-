##############################################################################
# Projetos Step Functions — orquestração segregada, um por projeto Glue.
#
# Repo:   modules/workload/stepfunctions/<projeto>/
# Machine: datamesh-<env>-sfn-<projeto>
#
# Igual ao Glue: pasta isolada para o suporte. Orquestra Lambda ingest ->
# Lambda enrich -> Glue projetar (so os jobs daquele glue_project).
#
# Novo projeto:
#   1. Pasta stepfunctions/<projeto>/ com orquestrar.asl.json.tftpl
#   2. Chave em local.step_projects (mesmo nome do glue_project)
#   3. Jobs Glue desse projeto entram na orquestração automaticamente
#      (hoje: 1 job; para encadear mais, edite o ASL dessa pasta)
#
# O Apply cria a machine. Não dispara execução (os jobs Glue custam DPU).
##############################################################################

locals {
  step_projects = {
    comercial = {
      description = "Ingest CSV, enriquece com Excel e projeta Glue (comercial)."
      definition  = "orquestrar.asl.json.tftpl"
    }
    vendas = {
      description = "Ingest CSV, enriquece com Excel e projeta Glue (vendas)."
      definition  = "orquestrar.asl.json.tftpl"
    }
  }

  step_glue_jobs = {
    for project, _cfg in local.step_projects : project => [
      for k, v in local.projections : {
        key  = k
        name = "${local.datamesh_name}-${v.glue_project}-${k}"
      } if v.glue_project == project
    ]
  }
}

resource "aws_iam_role" "sfn" {
  name = "${local.datamesh_name}-sfn"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "states.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "sfn_glue" {
  name = "${local.datamesh_name}-sfn-glue"
  role = aws_iam_role.sfn.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "StartGlueJobs"
        Effect = "Allow"
        Action = [
          "glue:StartJobRun",
          "glue:GetJobRun",
          "glue:GetJobRuns",
          "glue:BatchStopJobRun",
        ]
        Resource = "arn:aws:glue:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:job/${local.datamesh_name}-*"
      },
      {
        Sid    = "GlueJobSyncEvents"
        Effect = "Allow"
        Action = [
          "events:PutTargets",
          "events:PutRule",
          "events:DescribeRule",
        ]
        Resource = "arn:aws:events:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:rule/StepFunctionsGetEventsForGlueJobRule"
      },
      {
        Sid    = "InvokeProjectLambdas"
        Effect = "Allow"
        Action = ["lambda:InvokeFunction"]
        Resource = [
          "arn:aws:lambda:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:function:${local.datamesh_name}-lambda-*",
          "arn:aws:lambda:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:function:${local.datamesh_name}-lambda-*:*",
        ]
      },
      {
        Sid    = "SfnLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogDelivery",
          "logs:GetLogDelivery",
          "logs:UpdateLogDelivery",
          "logs:DeleteLogDelivery",
          "logs:ListLogDeliveries",
          "logs:PutResourcePolicy",
          "logs:DescribeResourcePolicies",
          "logs:DescribeLogGroups",
        ]
        Resource = "*"
      },
    ]
  })
}

resource "aws_cloudwatch_log_group" "sfn" {
  for_each = local.step_projects

  name              = "/aws/vendedlogs/states/${local.datamesh_name}-sfn-${each.key}"
  retention_in_days = 14

  tags = merge(local.common_tags, { GlueProject = each.key })
}

resource "aws_sfn_state_machine" "project" {
  for_each = local.step_projects

  name     = "${local.datamesh_name}-sfn-${each.key}"
  role_arn = aws_iam_role.sfn.arn
  type     = "STANDARD"

  definition = templatefile(
    "${path.module}/stepfunctions/${each.key}/${each.value.definition}",
    {
      comment_json    = jsonencode(each.value.description)
      job_name_json   = jsonencode(try(local.step_glue_jobs[each.key][0].name, "MISSING"))
      ingest_arn_json = jsonencode(aws_lambda_function.project["${each.key}-ingest"].arn)
      enrich_arn_json = jsonencode(aws_lambda_function.project["${each.key}-enrich"].arn)
    }
  )

  logging_configuration {
    log_destination        = "${aws_cloudwatch_log_group.sfn[each.key].arn}:*"
    include_execution_data = false
    level                  = "ERROR"
  }

  tags = merge(local.common_tags, {
    GlueProject = each.key
    StepProject = each.key
  })

  lifecycle {
    precondition {
      condition     = contains(keys(local.glue_projects), each.key)
      error_message = "step_projects.${each.key} precisa de um glue_project com o mesmo nome."
    }
    precondition {
      condition     = contains(keys(local.lambda_projects), each.key)
      error_message = "step_projects.${each.key} precisa de um lambda_project com o mesmo nome."
    }
    precondition {
      condition     = length(local.step_glue_jobs[each.key]) > 0
      error_message = "step_projects.${each.key} nao tem job Glue para orquestrar."
    }
  }

  depends_on = [
    aws_iam_role_policy.sfn_glue,
    aws_glue_job.pipeline,
    aws_lambda_function.project,
  ]
}
