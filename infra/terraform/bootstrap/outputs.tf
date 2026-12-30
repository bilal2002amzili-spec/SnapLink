output "storage_account_name" {
  value = azurerm_storage_account.state.name
}

# Transmis à la configuration "infra" par le Makefile.
output "infra_inputs" {
  value = {
    location                 = azurerm_resource_group.this.location
    bootstrap_resource_group = { id = azurerm_resource_group.this.id, name = azurerm_resource_group.this.name }
    ingress_ip               = { name = azurerm_public_ip.ingress.name, address = azurerm_public_ip.ingress.ip_address }
    github_principal_ids     = { for k, v in azurerm_user_assigned_identity.github : k => v.principal_id }
  }
}

# À enregistrer dans les environnements GitHub (identifiants, pas des secrets).
output "github_client_ids" {
  value = { for k, v in azurerm_user_assigned_identity.github : k => v.client_id }
}
