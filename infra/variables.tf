variable "subscription_id" {
  description = "Azure subscription where the stack is deployed."
  type        = string
}

variable "tenant_id" {
  description = "Microsoft Entra tenant that owns the subscription."
  type        = string
}

variable "location" {
  description = "Azure region supporting standalone AI Gateway and the selected Regional Standard OpenAI model."
  type        = string
  default     = "eastus2"
}

variable "name_prefix" {
  description = "Short workload name used to distinguish this stack from others in the same region."
  type        = string
  default     = "privateai"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,19}$", var.name_prefix))
    error_message = "Use 3 to 20 lowercase letters or digits, starting with a letter."
  }
}

variable "vnet_cidr" {
  description = "The VNet's private IPv4 /16. Choose a range that doesn't overlap networks that will connect to it."
  type        = string
  default     = "10.60.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.vnet_cidr)) && can(regex("^(10\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.|192\\.168\\.).+/16$", var.vnet_cidr))
    error_message = "Use a valid RFC 1918 IPv4 /16 CIDR."
  }
}

variable "openai_model" {
  description = "OpenAI model to deploy on Regional Standard. Capacity is in thousands of tokens per minute."
  type = object({
    name     = string
    version  = string
    capacity = optional(number, 10)
  })
  default = {
    name    = "gpt-5.1"
    version = "2025-11-13"
  }

  validation {
    condition     = var.openai_model.capacity >= 1 && floor(var.openai_model.capacity) == var.openai_model.capacity
    error_message = "Provide a positive whole number for the OpenAI deployment capacity."
  }
}
