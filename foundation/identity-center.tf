# ATENÇÃO: a *instância* do IAM Identity Center é habilitada UMA VEZ no
# console (Identity Center → Enable). Sem isso, o data source vem vazio e
# estes recursos são pulados até o próximo apply.
data "aws_ssoadmin_instances" "this" {}

locals {
  sso_available     = length(data.aws_ssoadmin_instances.this.arns) > 0
  sso_instance_arn  = local.sso_available ? tolist(data.aws_ssoadmin_instances.this.arns)[0] : null
  identity_store_id = local.sso_available ? tolist(data.aws_ssoadmin_instances.this.identity_store_ids)[0] : null
}

########################################
# Permission sets (perfis de acesso)
########################################
resource "aws_ssoadmin_permission_set" "admin" {
  count            = local.sso_available ? 1 : 0
  name             = "Administrator"
  description      = "Acesso administrativo."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT4H"
}

resource "aws_ssoadmin_managed_policy_attachment" "admin" {
  count              = local.sso_available ? 1 : 0
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.admin[0].arn
  managed_policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

resource "aws_ssoadmin_permission_set" "power" {
  count            = local.sso_available ? 1 : 0
  name             = "PowerUser"
  description      = "Acesso amplo, sem gestão de IAM."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"
}

resource "aws_ssoadmin_managed_policy_attachment" "power" {
  count              = local.sso_available ? 1 : 0
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.power[0].arn
  managed_policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

resource "aws_ssoadmin_permission_set" "readonly" {
  count            = local.sso_available ? 1 : 0
  name             = "ReadOnly"
  description      = "Somente leitura."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"
}

resource "aws_ssoadmin_managed_policy_attachment" "readonly" {
  count              = local.sso_available ? 1 : 0
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.readonly[0].arn
  managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

########################################
# Grupos de usuários
########################################
resource "aws_identitystore_group" "devs" {
  count             = local.sso_available ? 1 : 0
  identity_store_id = local.identity_store_id
  display_name      = "Devs"
  description       = "Time de desenvolvimento."
}

resource "aws_identitystore_group" "qa" {
  count             = local.sso_available ? 1 : 0
  identity_store_id = local.identity_store_id
  display_name      = "QA"
  description       = "Time de qualidade/homologação."
}

resource "aws_identitystore_group" "admins" {
  count             = local.sso_available ? 1 : 0
  identity_store_id = local.identity_store_id
  display_name      = "Admins"
  description       = "Administradores da plataforma."
}

########################################
# Atribuições: grupo + permission set + conta
########################################
resource "aws_ssoadmin_account_assignment" "devs_dev" {
  count              = local.sso_available ? 1 : 0
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.power[0].arn
  principal_id       = aws_identitystore_group.devs[0].group_id
  principal_type     = "GROUP"
  target_id          = aws_organizations_account.this["dev"].id
  target_type        = "AWS_ACCOUNT"
}

resource "aws_ssoadmin_account_assignment" "devs_hom" {
  count              = local.sso_available ? 1 : 0
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.readonly[0].arn
  principal_id       = aws_identitystore_group.devs[0].group_id
  principal_type     = "GROUP"
  target_id          = aws_organizations_account.this["hom"].id
  target_type        = "AWS_ACCOUNT"
}

resource "aws_ssoadmin_account_assignment" "qa_hom" {
  count              = local.sso_available ? 1 : 0
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.power[0].arn
  principal_id       = aws_identitystore_group.qa[0].group_id
  principal_type     = "GROUP"
  target_id          = aws_organizations_account.this["hom"].id
  target_type        = "AWS_ACCOUNT"
}

resource "aws_ssoadmin_account_assignment" "admins_all" {
  for_each           = local.sso_available ? aws_organizations_account.this : {}
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.admin[0].arn
  principal_id       = aws_identitystore_group.admins[0].group_id
  principal_type     = "GROUP"
  target_id          = each.value.id
  target_type        = "AWS_ACCOUNT"
}
