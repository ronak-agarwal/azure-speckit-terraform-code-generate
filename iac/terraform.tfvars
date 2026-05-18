# ---------------------------------------------------------------------------
# Dev defaults — UK South
# Update vnet_name / vnet_resource_group to match your spoke environment.
# ---------------------------------------------------------------------------

location            = "uksouth"
resource_group_name = "rg-appgw-spoke-dev"
name_prefix         = "appgw-dev"

# Pre-existing spoke VNet — update these values before running terraform plan
vnet_name           = "<update: spoke-vnet-name>"
vnet_resource_group = "<update: vnet-resource-group>"

# Subnet CIDRs — must fall within the spoke VNet address space
appgw_subnet_prefix   = "10.0.0.0/26"
backend_subnet_prefix = "10.0.0.64/28"

# Feature flags — both off by default
enable_multi_site = false
enable_e2e_tls    = false

# Key Vault certificate name (upload cert to KV before terraform apply)
certificate_name = "appgw-tls-cert"

# Sensitive variables — do NOT set here; supply via environment variables:
#   export TF_VAR_subscription_id="<your-spoke-subscription-id>"
#   export TF_VAR_admin_username="azureadmin"
#   export TF_VAR_admin_ssh_public_key="$(cat ~/.ssh/id_rsa.pub)"
