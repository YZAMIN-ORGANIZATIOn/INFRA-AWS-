variable "region" {
  description = "Região principal (São Paulo por padrão)."
  type        = string
  default     = "sa-east-1"
}

variable "github_org" {
  description = "Organização/usuário dono do repositório no GitHub."
  type        = string
}

variable "github_repo" {
  description = "Nome do repositório no GitHub."
  type        = string
}

# Cada ambiente = uma conta AWS. O 'branch' amarra o ambiente à branch
# que pode fazer deploy nele (via OIDC), garantindo isolamento.
variable "environments" {
  description = "Mapa de ambientes -> conta + branch de deploy."
  type = map(object({
    account_name = string
    email        = string
    branch       = string
  }))
}
