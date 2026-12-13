# ATENÇÃO: a *instância* do IAM Identity Center é habilitada UMA VEZ no
# console (um clique). A partir daí, tudo abaixo é gerenciado por Terraform.
data "aws_ssoadmin_instances" "this" {}

locals {
  sso_instance_arn  = tolist(data.aws_ssoadmin_instances.this.arns)[0]
  identity_store_id = tolist(data.aws_ssoadmin_instances.this.identity_store_ids)[0]
}

########################################
# Permission sets (perfis de acesso)
########################################
resource "aws_ssoadmin_permission_set" "admin" {
  name             = "Administrator"
  description      = "Acesso administrativo."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT4H"
}

resource "aws_ssoadmin_managed_policy_attachment" "admin" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.admin.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

resource "aws_ssoadmin_permission_set" "power" {
  name             = "PowerUser"
  description      = "Acesso amplo, sem gestão de IAM."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"
}

resource "aws_ssoadmin_managed_policy_attachment" "power" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.power.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

resource "aws_ssoadmin_permission_set" "readonly" {
  name             = "ReadOnly"
  description      = "Somente leitura."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"
}

resource "aws_ssoadmin_managed_policy_attachment" "readonly" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.readonly.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

########################################
# Grupos de usuários
########################################
resource "aws_identitystore_group" "devs" {
  identity_store_id = local.identity_store_id
  display_name      = "Devs"
  description       = "Time de desenvolvimento."
}

resource "aws_identitystore_group" "qa" {
  identity_store_id = local.identity_store_id
  display_name      = "QA"
  description       = "Time de qualidade/homologação."
}

resource "aws_identitystore_group" "admins" {
  identity_store_id = local.identity_store_id
  display_name      = "Admins"
  description       = "Administradores da plataforma."
}

########################################
# Atribuições: grupo + permission set + conta
########################################
# Devs -> PowerUser em DEV
resource "aws_ssoadmin_account_assignment" "devs_dev" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.power.arn
  principal_id       = aws_identitystore_group.devs.group_id
  principal_type     = "GROUP"
  target_id          = aws_organizations_account.this["dev"].id
  target_type        = "AWS_ACCOUNT"
}

# Devs -> ReadOnly em HOM (enxergam mas não mexem)
resource "aws_ssoadmin_account_assignment" "devs_hom" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.readonly.arn
  principal_id       = aws_identitystore_group.devs.group_id
  principal_type     = "GROUP"
  target_id          = aws_organizations_account.this["hom"].id
  target_type        = "AWS_ACCOUNT"
}

# QA -> PowerUser em HOM
resource "aws_ssoadmin_account_assignment" "qa_hom" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.power.arn
  principal_id       = aws_identitystore_group.qa.group_id
  principal_type     = "GROUP"
  target_id          = aws_organizations_account.this["hom"].id
  target_type        = "AWS_ACCOUNT"
}

# Admins -> Administrator em TODAS as contas
resource "aws_ssoadmin_account_assignment" "admins_all" {
  for_each           = aws_organizations_account.this
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.admin.arn
  principal_id       = aws_identitystore_group.admins.group_id
  principal_type     = "GROUP"
  target_id          = each.value.id
  target_type        = "AWS_ACCOUNT"
}
