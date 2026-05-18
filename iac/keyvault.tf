# T016 — Key Vault (AVM) + RBAC role assignment for Application Gateway identity.
# Certificate must be uploaded to this vault before running terraform apply.
# Key Vault name must be globally unique (3–24 alphanumeric chars + hyphens).
module "keyvault" {
  source  = "Azure/avm-res-keyvault-vault/azurerm"
  version = "= 0.10.2"

  name                = "${var.name_prefix}-kv"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current.tenant_id

  sku_name = "standard"

  # Dev: soft-delete with short retention for faster teardown cycles
  soft_delete_retention_days = 7
  purge_protection_enabled   = false

  # legacy_access_policies_enabled defaults to false — RBAC is used by default.
  # No enable_rbac_authorization needed; external role assignments work as-is.

  # Dev Baseline: public endpoint, access controlled via RBAC
  public_network_access_enabled = true

  tags             = local.tags
  enable_telemetry = false
}

# Grant the Application Gateway managed identity read access to certificates.
# Scoped to this Key Vault only — principle of least privilege.
resource "azurerm_role_assignment" "appgw_kv_cert_user" {
  scope                = module.keyvault.resource_id
  role_definition_name = "Key Vault Certificate User"
  principal_id         = azurerm_user_assigned_identity.appgw.principal_id
}
