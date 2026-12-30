output "cluster_name" {
  value = module.aks.name
}

output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

# Variables lues par Ansible.
output "ansible_vars" {
  value = {
    ingress_ip_name           = var.ingress_ip.name
    ingress_ip_resource_group = var.bootstrap_resource_group.name
    github_principal_ids      = var.github_principal_ids
  }
}

output "ingress_ip" {
  value = var.ingress_ip.address
}
