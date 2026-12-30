# Socle permanent : jamais détruit par "make down".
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

# L'abonnement vient de la variable d'environnement ARM_SUBSCRIPTION_ID.
provider "azurerm" {
  features {}
  storage_use_azuread             = true
  resource_provider_registrations = "none"
}

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "this" {
  name     = "snaplink-bootstrap"
  location = var.location

  lifecycle {
    prevent_destroy = true
  }
}

# --- État distant de Terraform ---
# Azure verrouille le fichier d'état (blob lease) pendant chaque opération.
resource "azurerm_storage_account" "state" {
  # Nom unique au monde, stable pour cet abonnement.
  name                            = "snaplinktf${substr(sha256(data.azurerm_client_config.current.subscription_id), 0, 10)}"
  resource_group_name             = azurerm_resource_group.this.name
  location                        = azurerm_resource_group.this.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false # accès par Entra ID uniquement
  allow_nested_items_to_be_public = false

  blob_properties {
    versioning_enabled = true
    delete_retention_policy {
      days = 7
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_storage_container" "state" {
  name               = "tfstate"
  storage_account_id = azurerm_storage_account.state.id

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_role_assignment" "state" {
  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

# --- Adresse publique fixe, conservée quand le cluster est recréé ---
resource "azurerm_public_ip" "ingress" {
  name                = "snaplink-ingress"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  allocation_method   = "Static"
  sku                 = "Standard"

  lifecycle {
    prevent_destroy = true
    # Kubernetes ajoute ses propres étiquettes quand il utilise l'adresse.
    ignore_changes = [tags]
  }
}

# --- Une identité GitHub Actions par environnement, sans mot de passe ---
resource "azurerm_user_assigned_identity" "github" {
  for_each            = var.environments
  name                = "snaplink-github-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
}

resource "azurerm_federated_identity_credential" "github" {
  for_each                  = var.environments
  name                      = "github-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.github[each.key].id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  # Seul un job GitHub lié à cet environnement peut obtenir un jeton.
  subject = "${var.github_subject_prefix}:environment:${each.key}"
}
