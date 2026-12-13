vpc_cidr = "10.10.0.0/16"
azs      = ["us-east-1a", "us-east-1b"]

# Catalogo do mesh (DEV e HOM): modules/workload/datamesh-products.tf
# Overlay só deste ambiente: passe data_products / projections no module "workload".
