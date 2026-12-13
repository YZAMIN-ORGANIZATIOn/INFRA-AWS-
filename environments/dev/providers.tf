# As credenciais vêm do ambiente:
#  - No CI: da role assumida via OIDC (configure-aws-credentials).
#  - Local: do seu perfil (ex.: AWS_PROFILE apontando para o ambiente).
provider "aws" {
  region = var.region
}
