terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }

  # Cada ambiente tem seu PRÓPRIO state, na PRÓPRIA conta.
  backend "s3" {
    bucket       = "sss-datamesh-tfstate-901666513674"
    key          = "workload/terraform.tfstate"
    region       = "sa-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
