# ---------------------------------------------------------------------------
# Core
# ---------------------------------------------------------------------------

variable "subscription_id" {
  description = "Azure subscription ID for the spoke subscription."
  type        = string
  sensitive   = true
}

variable "location" {
  description = "Azure region for all resources. Default: UK South."
  type        = string
  default     = "uksouth"
}

variable "resource_group_name" {
  description = "Name of the resource group to create for this deployment."
  type        = string
}

variable "name_prefix" {
  description = "Short prefix used to name all resources (e.g. 'appgw-dev')."
  type        = string
  default     = "appgw-dev"
}

variable "tags" {
  description = "Additional tags merged onto all resources. 'environment=dev' is always applied."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# Pre-existing spoke VNet (data source inputs)
# ---------------------------------------------------------------------------

variable "vnet_name" {
  description = "Name of the pre-existing spoke virtual network."
  type        = string
}

variable "vnet_resource_group" {
  description = "Resource group that contains the pre-existing spoke VNet."
  type        = string
}

# ---------------------------------------------------------------------------
# Networking — subnets
# ---------------------------------------------------------------------------

variable "appgw_subnet_prefix" {
  description = "CIDR prefix for the Application Gateway subnet. Must be /26 or larger."
  type        = string
}

variable "backend_subnet_prefix" {
  description = "CIDR prefix for the backend VM subnet. Must be /28 or larger."
  type        = string
}

# ---------------------------------------------------------------------------
# Feature flags
# ---------------------------------------------------------------------------

variable "enable_multi_site" {
  description = "Enable multi-site (hostname-based) routing on the Application Gateway."
  type        = bool
  default     = false
}

variable "hostnames" {
  description = "Hostnames for multi-site routing. Required when enable_multi_site = true."
  type        = list(string)
  default     = []

  validation {
    condition     = !var.enable_multi_site || length(var.hostnames) > 0
    error_message = "At least one hostname is required when enable_multi_site = true."
  }
}

variable "enable_e2e_tls" {
  description = "Encrypt traffic between Application Gateway and backend VMs (port 443)."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# Certificates
# ---------------------------------------------------------------------------

variable "certificate_name" {
  description = "Name of the TLS certificate object stored in Key Vault."
  type        = string
}

# ---------------------------------------------------------------------------
# Backend VMs
# ---------------------------------------------------------------------------

variable "admin_username" {
  description = "Admin username for the backend Linux VMs."
  type        = string
  sensitive   = true
}

variable "admin_ssh_public_key" {
  description = "SSH public key for admin access to backend Linux VMs (OpenSSH format)."
  type        = string
  sensitive   = true
}
