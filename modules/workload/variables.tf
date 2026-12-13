variable "environment" {
  description = "Nome do ambiente (dev/hom/prod). Usado em nomes e tags."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR da VPC do ambiente."
  type        = string
}

variable "azs" {
  description = "Zonas de disponibilidade usadas."
  type        = list(string)
}

variable "data_products" {
  description = "Tabelas Glue extras (overlay). O catalogo oficial e local.mesh_pipelines em datamesh-products.tf."
  type = map(object({
    description = optional(string, "")
    layer       = optional(string, "bronze")
    format      = optional(string, "parquet")
    seed_csv    = optional(string)
    columns = list(object({
      name = string
      type = string
    }))
  }))
  default = {}
}

variable "projections" {
  description = "Jobs Glue extras (overlay). O catalogo oficial e local.mesh_pipelines em datamesh-products.tf."
  type = map(object({
    glue_project = string
    source_table = string
    target_table = string
    columns      = list(string)
    args         = optional(map(string), {})
  }))
  default = {}
}
