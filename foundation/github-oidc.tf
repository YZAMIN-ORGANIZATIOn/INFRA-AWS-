module "github_oidc_dev" {
  source             = "../modules/github-oidc"
  providers          = { aws = aws.dev }
  github_org         = var.github_org
  github_repo        = var.github_repo
  branch             = var.environments["dev"].branch
  github_environment = "dev"
}

module "github_oidc_hom" {
  source             = "../modules/github-oidc"
  providers          = { aws = aws.hom }
  github_org         = var.github_org
  github_repo        = var.github_repo
  branch             = var.environments["hom"].branch
  github_environment = "hom"
}

module "github_oidc_prod" {
  source             = "../modules/github-oidc"
  providers          = { aws = aws.prod }
  github_org         = var.github_org
  github_repo        = var.github_repo
  branch             = var.environments["prod"].branch
  github_environment = "prod"
}
