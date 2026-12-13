# Chama o MESMO módulo em todos os ambientes -> infra idêntica.
# A única diferença legítima entre ambientes vem do terraform.tfvars.
module "workload" {
  source      = "../../modules/workload"
  environment = "prod"
  vpc_cidr    = var.vpc_cidr
  azs         = var.azs
}
