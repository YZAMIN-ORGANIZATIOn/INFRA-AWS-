data "aws_organizations_organization" "this" {
}

# OU que agrupa as contas de workload (dev/hom/prod).
resource "aws_organizations_organizational_unit" "workloads" {
  name      = "Workloads"
  parent_id = data.aws_organizations_organization.this.roots[0].id
}

# Uma conta AWS por ambiente. Cada e-mail precisa ser único.
resource "aws_organizations_account" "this" {
  for_each = var.environments

  name      = each.value.account_name
  email     = each.value.email
  parent_id = aws_organizations_organizational_unit.workloads.id
  role_name = "OrganizationAccountAccessRole"

  # Fechar conta é um processo manual da AWS; evita destruição acidental.
  lifecycle {
    ignore_changes  = [role_name]
    prevent_destroy = true
  }
}
