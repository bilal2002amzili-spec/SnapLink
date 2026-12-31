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
    base_domain               = local.base_domain
  }
}

# Domaine sans achat : sslip.io fait correspondre <nom>.<ip>.sslip.io à cette adresse.
locals {
  base_domain = "${var.ingress_ip.address}.sslip.io"
}

output "base_domain" {
  value = local.base_domain
}

output "ingress_ip" {
  value = var.ingress_ip.address
}
