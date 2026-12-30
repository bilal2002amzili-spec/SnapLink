terraform {
  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
    }
  }
}

# Identité du cluster, avec deux rôles sur mesure plutôt que "Network Contributor".
resource "azurerm_user_assigned_identity" "aks" {
  name                = "${var.name}-aks"
  resource_group_name = var.resource_group.name
  location            = var.location
}

resource "azurerm_role_definition" "ingress_ip" {
  name        = "${var.name}-use-public-ip"
  scope       = var.ip_resource_group
  description = "Utiliser une adresse IP publique existante, sans pouvoir la supprimer"
  permissions {
    actions = [
      "Microsoft.Network/publicIPAddresses/read",
      "Microsoft.Network/publicIPAddresses/join/action",
      # Kubernetes étiquette l'adresse avec le nom du Service qui l'utilise.
      "Microsoft.Network/publicIPAddresses/write",
    ]
  }
  assignable_scopes = [var.ip_resource_group]
}

resource "azurerm_role_assignment" "ingress_ip" {
  scope              = var.ip_resource_group
  role_definition_id = azurerm_role_definition.ingress_ip.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.aks.principal_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_role_definition" "subnet" {
  name        = "${var.name}-join-subnet"
  scope       = var.resource_group.id
  description = "Placer les nœuds et le load balancer dans le sous-réseau"
  permissions {
    actions = [
      "Microsoft.Network/virtualNetworks/subnets/read",
      "Microsoft.Network/virtualNetworks/subnets/join/action",
    ]
  }
  assignable_scopes = [var.resource_group.id]
}

resource "azurerm_role_assignment" "subnet" {
  scope              = var.subnet_id
  role_definition_id = azurerm_role_definition.subnet.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.aks.principal_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_kubernetes_cluster" "this" {
  name                = var.name
  resource_group_name = var.resource_group.name
  location            = var.location
  dns_prefix          = var.name
  kubernetes_version  = var.kubernetes_version
  sku_tier            = "Free"

  # Connexion par Entra ID seulement, droits gérés par Azure RBAC.
  local_account_disabled = true
  azure_active_directory_role_based_access_control {
    tenant_id          = var.tenant_id
    azure_rbac_enabled = true
  }

  default_node_pool {
    name                 = "system"
    vm_size              = var.node_size
    vnet_subnet_id       = var.subnet_id
    auto_scaling_enabled = true
    min_count            = 1
    max_count            = 2
    os_disk_size_gb      = 64
    max_pods             = 60
    # Nom du pool provisoire si Terraform doit changer la taille des nœuds.
    temporary_name_for_rotation = "tmp"
    upgrade_settings {
      max_surge = "1"
    }
  }

  # Le pool ci-dessus suffit : AKS ne doit pas créer d'autres tailles de VM.
  node_provisioning_profile {
    mode = "Manual"
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  # Les pods ont leur propre plage ; Cilium applique les NetworkPolicies.
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    load_balancer_sku   = "standard"
    pod_cidr            = "10.244.0.0/16"
    service_cidr        = "10.0.0.0/16"
    dns_service_ip      = "10.0.0.10"
  }

  # Le nombre de nœuds appartient à l'autoscaler.
  lifecycle {
    ignore_changes = [default_node_pool[0].node_count]
  }

  depends_on = [azurerm_role_assignment.subnet, azurerm_role_assignment.ingress_ip]
}

# Administrateur : la personne qui lance Terraform.
resource "azurerm_role_assignment" "admin" {
  scope                = azurerm_kubernetes_cluster.this.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = var.admin_object_id
}

# GitHub Actions peut seulement récupérer l'adresse du cluster.
# Ses droits dans chaque namespace sont donnés par Ansible.
resource "azurerm_role_assignment" "deployer" {
  for_each             = var.deployer_ids
  scope                = azurerm_kubernetes_cluster.this.id
  role_definition_name = "Azure Kubernetes Service Cluster User Role"
  principal_id         = each.value
  principal_type       = "ServicePrincipal"
}
