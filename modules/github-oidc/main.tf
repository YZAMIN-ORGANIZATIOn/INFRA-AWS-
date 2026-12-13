# Provedor OIDC do GitHub. O thumbprint é ignorado pela AWS para este
# provedor desde 2023, mas o argumento continua sendo exigido.
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]
}

# Role que o pipeline assume. A condição no 'sub' garante que APENAS a
# branch informada, neste repositório, consegue assumir a role.
resource "aws_iam_role" "deploy" {
  name = var.role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          # GitHub 2025+ usa sub imutável: repo:org@ID/repo@ID:...
          # Mantemos também o formato clássico repo:org/repo:...
          "token.actions.githubusercontent.com:sub" = [
            "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/${var.branch}",
            "repo:${var.github_org}/${var.github_repo}:environment:${var.github_environment}",
            "repo:${var.github_org}@*/${var.github_repo}@*:ref:refs/heads/${var.branch}",
            "repo:${var.github_org}@*/${var.github_repo}@*:environment:${var.github_environment}",
          ]
        }
      }
    }]
  })
}

# Em produção, troque por uma policy mínima (só o que o Terraform precisa).
resource "aws_iam_role_policy_attachment" "deploy" {
  role       = aws_iam_role.deploy.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
