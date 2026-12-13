##############################################################################
# ESTE É O "MOLDE" DO AMBIENTE.
#
# Tudo aqui é aplicado IGUALMENTE em dev/hom/prod. O que muda entre ambientes
# são apenas as VARIÁVEIS (CIDR, tamanhos, contagem, etc.) vindas do tfvars
# de cada pasta em environments/. É isso que mantém os ambientes idênticos:
# uma única definição, parametrizada.
#
# Substitua o exemplo abaixo (VPC + Data Mesh) pela sua infra real.
# Novas tabelas: datamesh-products.tf. Glue: scripts/<projeto>/. Lambda: lambdas/<projeto>/. Step Functions: stepfunctions/<projeto>/.
##############################################################################

locals {
  name = "app-${var.environment}"
  common_tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
    Project     = "app"
  }
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = merge(local.common_tags, { Name = "${local.name}-vpc" })
}

resource "aws_subnet" "public" {
  for_each = { for idx, az in var.azs : az => idx }

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, each.value)
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "${local.name}-public-${each.key}"
    Tier = "public"
  })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(local.common_tags, { Name = "${local.name}-igw" })
}
