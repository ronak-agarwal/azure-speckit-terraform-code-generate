output "appgw_public_ip" {
  description = "Public IP address of the Application Gateway frontend."
  value       = azurerm_public_ip.appgw.ip_address
}

output "appgw_id" {
  description = "Resource ID of the Application Gateway."
  value       = azurerm_application_gateway.main.id
}

output "vm_private_ips" {
  description = "Private IP addresses of the backend Linux VMs."
  value = {
    vm_01 = module.vm_backend["01"].virtual_machine_azurerm.private_ip_address
    vm_02 = module.vm_backend["02"].virtual_machine_azurerm.private_ip_address
  }
}

output "keyvault_uri" {
  description = "URI of the Key Vault. Use this to upload TLS certificates before apply."
  value       = module.keyvault.uri
}

output "keyvault_id" {
  description = "Resource ID of the Key Vault."
  value       = module.keyvault.resource_id
}

output "managed_identity_id" {
  description = "Resource ID of the user-assigned managed identity attached to the Application Gateway."
  value       = azurerm_user_assigned_identity.appgw.id
}

output "managed_identity_principal_id" {
  description = "Principal ID of the managed identity (use for additional role assignments)."
  value       = azurerm_user_assigned_identity.appgw.principal_id
}
