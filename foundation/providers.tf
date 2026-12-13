# Provider padrão = management account (onde a Organization vive).
provider "aws" {
  region = var.region
}

provider "aws" {
  alias  = "dev"
  region = var.region
  assume_role {
    role_arn = "arn:aws:iam::${aws_organizations_account.this["dev"].id}:role/OrganizationAccountAccessRole"
  }
}

provider "aws" {
  alias  = "hom"
  region = var.region
  assume_role {
    role_arn = "arn:aws:iam::${aws_organizations_account.this["hom"].id}:role/OrganizationAccountAccessRole"
  }
}

provider "aws" {
  alias  = "prod"
  region = var.region
  assume_role {
    role_arn = "arn:aws:iam::${aws_organizations_account.this["prod"].id}:role/OrganizationAccountAccessRole"
  }
}
