# Partie jetable : créée par "make up", détruite par "make down".
terraform {
  required_version = "~> 1.17"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
  }
  backend "azurerm" {}
}

provider "azurerm" {
  features {}
  resource_provider_registrations = "none"
}

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "this" {
  name     = "snaplink-infra"
  location = var.location
}

module "network" {
  source              = "../modules/network"
  name                = "snaplink"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
}

module "aks" {
  source             = "../modules/aks"
  name               = "snaplink"
  resource_group     = { id = azurerm_resource_group.this.id, name = azurerm_resource_group.this.name }
  location           = var.location
  kubernetes_version = var.kubernetes_version
  node_size          = var.node_size
  subnet_id          = module.network.subnet_id
  ip_resource_group  = var.bootstrap_resource_group.id
  tenant_id          = data.azurerm_client_config.current.tenant_id
  admin_object_id    = data.azurerm_client_config.current.object_id
  deployer_ids       = var.github_principal_ids
}
