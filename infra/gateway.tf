locals {
  gateway_name      = "aigw-${substr(var.name_prefix, 0, 10)}-${local.name_suffix}"
  gateway_type      = "Microsoft.ApiManagement/aigateways"
  gateway_api       = "2026-11-01"
  gateway_workspace = "${azapi_resource.gateway.id}/workspaces/default"
}

resource "azapi_resource" "gateway" {
  type      = "${local.gateway_type}@${local.gateway_api}"
  name      = local.gateway_name
  parent_id = azurerm_resource_group.this.id
  location  = azurerm_resource_group.this.location
  tags      = local.tags

  identity {
    type = "SystemAssigned"
  }

  body = {
    properties = {
      publicNetworkAccess = "Disabled"
      backend = {
        subnet = { id = azurerm_subnet.gateway.id }
      }
    }
  }

  schema_validation_enabled = false
  response_export_values    = ["properties.frontend.defaultHostname", "properties.publicNetworkAccess"]

  lifecycle {
    postcondition {
      condition     = try(self.output.properties.publicNetworkAccess == "Disabled", false)
      error_message = "Azure did not confirm that public network access is disabled on AI Gateway."
    }
  }

  timeouts {
    create = "60m"
  }

  depends_on = [azurerm_subnet_network_security_group_association.gateway]
}

data "azapi_resource_list" "gateway_private_link" {
  type      = "${local.gateway_type}/privateLinkResources@${local.gateway_api}"
  parent_id = azapi_resource.gateway.id

  response_export_values = {
    dns_zones = "value[?properties.groupId=='Gateway'].properties.requiredZoneNames[]"
  }

  lifecycle {
    postcondition {
      condition     = try(length(self.output.dns_zones) == 1, false)
      error_message = "AI Gateway did not report exactly one Private Link DNS zone for the Gateway subresource."
    }
  }
}

module "gateway_private_link" {
  source = "./modules/private-link"

  name                = "pep-aigw"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  virtual_network_id  = azurerm_virtual_network.this.id
  subnet_id           = azurerm_subnet.private_endpoints.id
  resource_id         = azapi_resource.gateway.id
  subresource_name    = "Gateway"
  tags                = local.tags

  dns_zones = {
    gateway = one(data.azapi_resource_list.gateway_private_link.output.dns_zones)
  }
}

resource "azurerm_role_assignment" "gateway_foundry" {
  scope                            = azurerm_cognitive_account.foundry.id
  role_definition_name             = "Foundry User"
  principal_id                     = azapi_resource.gateway.identity[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

resource "azapi_resource" "foundry_provider" {
  type      = "${local.gateway_type}/workspaces/modelProviders@${local.gateway_api}"
  name      = "foundry-private"
  parent_id = local.gateway_workspace

  body = {
    properties = {
      modelProviderType = "Foundry"
      displayName       = "Private Microsoft Foundry"
      foundry = {
        endpoint    = { url = "${trimsuffix(azurerm_cognitive_account.foundry.endpoint, "/")}/" }
        resourceIds = [azurerm_cognitive_account.foundry.id]
      }
      authentication = {
        managedIdentity = { resource = "https://cognitiveservices.azure.com/" }
      }
    }
  }

  schema_validation_enabled = false
  depends_on                = [azurerm_role_assignment.gateway_foundry, module.foundry_private_link]
}

resource "azapi_resource" "openai_model" {
  type      = "${local.gateway_type}/workspaces/modelProviders/models@${local.gateway_api}"
  name      = azurerm_cognitive_deployment.openai.name
  parent_id = azapi_resource.foundry_provider.id

  body = {
    properties = {
      displayName        = azurerm_cognitive_deployment.openai.name
      supportedEndpoints = ["/openai/v1/chat/completions"]
      deployment = {
        resourceId   = azurerm_cognitive_deployment.openai.id
        modelName    = azurerm_cognitive_deployment.openai.model[0].name
        modelVersion = azurerm_cognitive_deployment.openai.model[0].version
      }
    }
  }

  schema_validation_enabled = false
}

resource "azapi_resource" "chat_alias" {
  type      = "${local.gateway_type}/workspaces/aliases@${local.gateway_api}"
  name      = "private-chat"
  parent_id = local.gateway_workspace

  body = {
    properties = {
      backendModels = [{ resourceId = azapi_resource.openai_model.id }]
    }
  }

  schema_validation_enabled = false
  depends_on                = [module.gateway_private_link]
}
