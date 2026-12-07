output "resource_group_name" {
  description = "Resource group for the private AI stack."
  value       = azurerm_resource_group.this.name
}

output "virtual_network_id" {
  description = "VNet clients must be able to route to and resolve private DNS from."
  value       = azurerm_virtual_network.this.id
}

output "gateway_name" {
  description = "Standalone Azure AI Gateway resource name."
  value       = azapi_resource.gateway.name
}

output "gateway_id" {
  description = "ARM ID of the standalone Azure AI Gateway."
  value       = azapi_resource.gateway.id
}

output "chat_completions_url" {
  description = "Private HTTPS POST endpoint for Azure OpenAI-compatible chat completions."
  value       = "https://${azapi_resource.gateway.output.properties.frontend.defaultHostname}/default/models/openai/v1/chat/completions"
}

output "model_alias" {
  description = "Model name that callers send to the gateway."
  value       = azapi_resource.chat_alias.name
}

output "model_alias_id" {
  description = "ARM scope for client AI Gateway Models User role assignments."
  value       = azapi_resource.chat_alias.id
}

output "foundry_project_endpoint" {
  description = "Project endpoint for Foundry clients with VNet access and appropriate RBAC."
  value       = "https://${local.foundry_name}.services.ai.azure.com/api/projects/${azurerm_cognitive_account_project.foundry.name}"
}

output "foundry_openai_endpoint" {
  description = "Azure OpenAI endpoint behind the Foundry private endpoint."
  value       = local.openai_endpoint
}

output "foundry_provider_endpoint" {
  description = "Foundry HTTPS endpoint used by the AI Gateway model provider."
  value       = azurerm_cognitive_account.foundry.endpoint
}

output "model_deployment_name" {
  description = "Deployment name to use as model in gateway requests."
  value       = azurerm_cognitive_deployment.openai.name
}

output "private_endpoint_ips" {
  description = "Private IP addresses to compare against DNS results from the VNet."
  value = {
    gateway = module.gateway_private_link.private_ip_address
    foundry = module.foundry_private_link.private_ip_address
  }
}
