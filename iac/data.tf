# Current Azure client — needed for Key Vault tenant_id
data "azurerm_client_config" "current" {}

# Pre-existing spoke VNet — read-only; not managed by this deployment (FR-015)
data "azurerm_virtual_network" "spoke" {
  name                = var.vnet_name
  resource_group_name = var.vnet_resource_group
}

# Resource group for all new resources created by this deployment
resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.tags
}
