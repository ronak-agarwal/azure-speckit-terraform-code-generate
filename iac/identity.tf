# T014 — User-assigned managed identity for Application Gateway.
# This identity is granted Key Vault Certificate User access in keyvault.tf,
# enabling the Application Gateway to read certificates without shared keys.
resource "azurerm_user_assigned_identity" "appgw" {
  name                = "id-${var.name_prefix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  tags                = local.tags
}
