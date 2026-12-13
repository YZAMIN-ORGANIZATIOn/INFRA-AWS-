# Usuários do portal (Identity Center). Não são o root das contas —
# são logins para https://d-90667c738a.awsapps.com/start
resource "aws_identitystore_user" "env" {
  for_each = local.sso_available ? var.environments : {}

  identity_store_id = local.identity_store_id
  user_name         = each.value.email
  display_name      = each.value.account_name

  name {
    given_name  = each.key
    family_name = "santos"
  }

  emails {
    value   = each.value.email
    primary = true
    type    = "Work"
  }
}

resource "aws_identitystore_group_membership" "dev_in_devs" {
  count = local.sso_available && contains(keys(var.environments), "dev") ? 1 : 0

  identity_store_id = local.identity_store_id
  group_id          = aws_identitystore_group.devs[0].group_id
  member_id         = aws_identitystore_user.env["dev"].user_id
}

resource "aws_identitystore_group_membership" "hom_in_qa" {
  count = local.sso_available && contains(keys(var.environments), "hom") ? 1 : 0

  identity_store_id = local.identity_store_id
  group_id          = aws_identitystore_group.qa[0].group_id
  member_id         = aws_identitystore_user.env["hom"].user_id
}
