# T017 — Two Linux backend VMs (AVM).
# Standard_B2s: burstable, cost-optimised for dev workloads.
# No public IP — accessible only via the Application Gateway.
# SSH key auth only; password authentication is disabled.
module "vm_backend" {
  source  = "Azure/avm-res-compute-virtualmachine/azurerm"
  version = "= 0.20.0"

  for_each = toset(["01", "02"])

  name                = "vm-backend-${each.key}"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location

  os_type  = "Linux"
  sku_size = "Standard_B2s"
  zone     = null

  source_image_reference = {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  os_disk = {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = 30
  }

  network_interfaces = {
    nic = {
      name = "nic-backend-${each.key}"
      ip_configurations = {
        ipconfig1 = {
          name                          = "ipconfig1"
          private_ip_address_allocation = "Dynamic"
          private_ip_subnet_resource_id = azurerm_subnet.backend.id
          create_public_ip_address      = false
        }
      }
    }
  }

  # Credentials via account_credentials — no top-level admin_username/admin_ssh_keys
  account_credentials = {
    admin_credentials = {
      username                           = var.admin_username
      ssh_keys                           = [var.admin_ssh_public_key]
      generate_admin_password_or_ssh_key = false
    }
    password_authentication_disabled = true
  }

  tags             = local.tags
  enable_telemetry = false
}
