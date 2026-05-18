# ---------------------------------------------------------------------------
# Subnets — provisioned inside the pre-existing spoke VNet
# ---------------------------------------------------------------------------

# T009 — AppGW subnet (/26 minimum, dedicated — no other resource types allowed)
resource "azurerm_subnet" "appgw" {
  name                 = "snet-appgw"
  resource_group_name  = data.azurerm_virtual_network.spoke.resource_group_name
  virtual_network_name = data.azurerm_virtual_network.spoke.name
  address_prefixes     = [var.appgw_subnet_prefix]
}

# T010 — Backend subnet (/28 minimum, private — no direct internet inbound)
resource "azurerm_subnet" "backend" {
  name                 = "snet-backend"
  resource_group_name  = data.azurerm_virtual_network.spoke.resource_group_name
  virtual_network_name = data.azurerm_virtual_network.spoke.name
  address_prefixes     = [var.backend_subnet_prefix]
}

# ---------------------------------------------------------------------------
# T011 — NSG: Application Gateway subnet
# Rules: allow 80 + 443 from Internet, allow GatewayManager 65200-65535,
#        deny all other inbound. Outbound to backend on 80/443.
# ---------------------------------------------------------------------------
module "nsg_appgw" {
  source  = "Azure/avm-res-network-networksecuritygroup/azurerm"
  version = "= 0.5.1"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  name                = "nsg-appgw"

  security_rules = {
    allow_http_inbound = {
      name                       = "Allow-HTTP-Inbound"
      priority                   = 100
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "80"
      source_address_prefix      = "Internet"
      destination_address_prefix = "*"
    }
    allow_https_inbound = {
      name                       = "Allow-HTTPS-Inbound"
      priority                   = 110
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "443"
      source_address_prefix      = "Internet"
      destination_address_prefix = "*"
    }
    allow_gateway_manager = {
      name                       = "Allow-GatewayManager-Inbound"
      priority                   = 120
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "65200-65535"
      source_address_prefix      = "GatewayManager"
      destination_address_prefix = "*"
    }
    deny_all_inbound = {
      name                       = "Deny-All-Inbound"
      priority                   = 4096
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "*"
      destination_address_prefix = "*"
    }
    allow_backend_outbound = {
      name                       = "Allow-Backend-Outbound"
      priority                   = 100
      direction                  = "Outbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_ranges    = ["80", "443"]
      source_address_prefix      = "*"
      destination_address_prefix = var.backend_subnet_prefix
    }
  }

  tags             = local.tags
  enable_telemetry = false
}

# T012 — NSG: Backend subnet
# Rules: allow inbound from AppGW subnet only, deny all direct internet inbound.
module "nsg_backend" {
  source  = "Azure/avm-res-network-networksecuritygroup/azurerm"
  version = "= 0.5.1"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  name                = "nsg-backend"

  security_rules = {
    allow_appgw_inbound = {
      name                       = "Allow-AppGW-Inbound"
      priority                   = 100
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_ranges    = ["80", "443"]
      source_address_prefix      = var.appgw_subnet_prefix
      destination_address_prefix = "*"
    }
    allow_azure_lb = {
      name                       = "Allow-AzureLoadBalancer-Inbound"
      priority                   = 110
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "AzureLoadBalancer"
      destination_address_prefix = "*"
    }
    deny_all_inbound = {
      name                       = "Deny-All-Inbound"
      priority                   = 4096
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "*"
      destination_address_prefix = "*"
    }
  }

  tags             = local.tags
  enable_telemetry = false
}

# T013 — Associate NSGs with their respective subnets
resource "azurerm_subnet_network_security_group_association" "appgw" {
  subnet_id                 = azurerm_subnet.appgw.id
  network_security_group_id = module.nsg_appgw.resource_id
}

resource "azurerm_subnet_network_security_group_association" "backend" {
  subnet_id                 = azurerm_subnet.backend.id
  network_security_group_id = module.nsg_backend.resource_id
}
