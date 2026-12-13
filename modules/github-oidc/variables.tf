variable "github_org"  { type = string }
variable "github_repo" { type = string }
variable "branch" {
  description = "Branch autorizada a assumir esta role de deploy."
  type        = string
}

variable "github_environment" {
  description = "GitHub Environment do job (o token OIDC usa sub environment:NOME quando o workflow declara environment:)."
  type        = string
}
variable "role_name" {
  type    = string
  default = "github-actions-deploy"
}
