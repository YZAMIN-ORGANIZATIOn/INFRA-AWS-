output "account_ids" {
  description = "IDs das contas por ambiente."
  value       = { for k, v in aws_organizations_account.this : k => v.id }
}

output "identity_store_id" {
  description = "ID do Identity Store (nulo até habilitar o IAM Identity Center)."
  value       = local.identity_store_id
}

output "access_portal_url" {
  description = "Link único do portal (DEV e HOM). Envie para o time."
  value       = "https://d-90667c738a.awsapps.com/start"
}

output "portal_usernames" {
  description = "Logins do portal (username = e-mail do tfvars)."
  value       = { for k, u in aws_identitystore_user.env : k => u.user_name }
}

output "github_deploy_role_arns" {
  description = "ARNs das roles que o GitHub Actions assume."
  value = {
    dev  = module.github_oidc_dev.role_arn
    hom  = module.github_oidc_hom.role_arn
    prod = module.github_oidc_prod.role_arn
  }
}
