locals {
  foundry_name    = "ai-${var.name_prefix}-${local.name_suffix}"
  openai_endpoint = "https://${local.foundry_name}.openai.azure.com"
}

resource "azurerm_cognitive_account" "foundry" {
  name                          = local.foundry_name
  resource_group_name           = azurerm_resource_group.this.name
  location                      = azurerm_resource_group.this.location
  kind                          = "AIServices"
  sku_name                      = "S0"
  custom_subdomain_name         = local.foundry_name
  project_management_enabled    = true
  public_network_access_enabled = false
  local_auth_enabled            = false
  tags                          = local.tags

  identity {
    type = "SystemAssigned"
  }

  network_acls {
    default_action = "Deny"
    bypass         = "None"
  }
}

resource "azurerm_cognitive_account_project" "foundry" {
  name                 = "proj-${var.name_prefix}"
  cognitive_account_id = azurerm_cognitive_account.foundry.id
  location             = azurerm_cognitive_account.foundry.location
  display_name         = "Private Foundry"
  tags                 = local.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_cognitive_deployment" "openai" {
  name                 = var.openai_model.name
  cognitive_account_id = azurerm_cognitive_account.foundry.id

  model {
    format  = "OpenAI"
    name    = var.openai_model.name
    version = var.openai_model.version
  }

  sku {
    name     = "Standard"
    capacity = var.openai_model.capacity
  }

  version_upgrade_option = "OnceCurrentVersionExpired"
}

module "foundry_private_link" {
  source = "./modules/private-link"

  name                = "pep-foundry"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  virtual_network_id  = azurerm_virtual_network.this.id
  subnet_id           = azurerm_subnet.private_endpoints.id
  resource_id         = azurerm_cognitive_account.foundry.id
  subresource_name    = "account"
  tags                = local.tags

  dns_zones = {
    cognitive_services = "privatelink.cognitiveservices.azure.com"
    openai             = "privatelink.openai.azure.com"
    foundry            = "privatelink.services.ai.azure.com"
  }
}
