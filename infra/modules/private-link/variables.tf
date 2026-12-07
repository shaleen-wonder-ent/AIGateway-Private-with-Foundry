variable "name" {
  description = "Private endpoint name."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the endpoint and DNS zones."
  type        = string
}

variable "location" {
  description = "Azure region of the VNet."
  type        = string
}

variable "virtual_network_id" {
  description = "VNet to link to the private DNS zones."
  type        = string
}

variable "subnet_id" {
  description = "Subnet where the private endpoint is placed."
  type        = string
}

variable "resource_id" {
  description = "Azure resource to connect via Private Link."
  type        = string
}

variable "subresource_name" {
  description = "Private Link group ID of the connected service."
  type        = string
}

variable "dns_zones" {
  description = "Private DNS zone names keyed by a known logical name, even if the zone name comes from Azure."
  type        = map(string)
}

variable "tags" {
  description = "Tags applied to the resources in the module."
  type        = map(string)
}
