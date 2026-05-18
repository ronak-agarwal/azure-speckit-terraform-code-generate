# ---------------------------------------------------------------------------
# Locals — feature-flag-driven configuration for multi-site and e2e TLS.
# Centralising these here keeps the resource block declarative.
# ---------------------------------------------------------------------------
locals {
  tags = merge({ environment = "dev" }, var.tags)

  # Backend port/protocol changes with e2e TLS flag
  backend_port     = var.enable_e2e_tls ? 443 : 80
  backend_protocol = var.enable_e2e_tls ? "Https" : "Http"

  # Hostnames list — at least one entry needed for redirect target when multi-site on
  effective_hostnames = var.enable_multi_site ? var.hostnames : ["default"]

  # Backend VM private IPs (resolved at apply time from AVM module output)
  backend_ips = [
    module.vm_backend["01"].virtual_machine_azurerm.private_ip_address,
    module.vm_backend["02"].virtual_machine_azurerm.private_ip_address,
  ]

  # Key Vault certificate secret URI (versionless — AppGW always fetches latest)
  kv_cert_secret_id = "${trimsuffix(module.keyvault.uri, "/")}/secrets/${var.certificate_name}"
}

# ---------------------------------------------------------------------------
# T018 — Public IP for Application Gateway frontend
# ---------------------------------------------------------------------------
resource "azurerm_public_ip" "appgw" {
  name                = "pip-${var.name_prefix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  sku                 = "Standard"
  allocation_method   = "Static"
  tags                = local.tags
}

# ---------------------------------------------------------------------------
# WAF Policy — OWASP 3.2, detection mode (Baseline for dev)
# ---------------------------------------------------------------------------
resource "azurerm_web_application_firewall_policy" "appgw" {
  name                = "wafpol-${var.name_prefix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location

  policy_settings {
    enabled                     = true
    mode                        = "Detection"
    request_body_check          = true
    max_request_body_size_in_kb = 128
    file_upload_limit_in_mb     = 100
  }

  managed_rules {
    managed_rule_set {
      type    = "OWASP"
      version = "3.2"
    }
  }

  tags = local.tags
}

# ---------------------------------------------------------------------------
# T019 — Application Gateway WAF_v2
# Using native azurerm_application_gateway for full dynamic-block support
# needed by the multi-site and e2e-TLS feature flags. The AVM module wraps
# this resource; using it directly here ensures correct dynamic behaviour.
# ---------------------------------------------------------------------------
resource "azurerm_application_gateway" "main" {
  name                = "appgw-${var.name_prefix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location

  # WAF_v2 is the only SKU that supports WAF — justified Baseline exception.
  sku {
    name     = "WAF_v2"
    tier     = "WAF_v2"
    capacity = 1
  }

  firewall_policy_id = azurerm_web_application_firewall_policy.appgw.id

  # Managed identity — used to pull TLS certs from Key Vault (no shared keys)
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.appgw.id]
  }

  # AppGW must live in its dedicated subnet (snet-appgw)
  gateway_ip_configuration {
    name      = "gwip"
    subnet_id = azurerm_subnet.appgw.id
  }

  # ---------------------------------------------------------------------------
  # Frontend
  # ---------------------------------------------------------------------------
  frontend_ip_configuration {
    name                 = "feip-public"
    public_ip_address_id = azurerm_public_ip.appgw.id
  }

  frontend_port {
    name = "port-80"
    port = 80
  }

  frontend_port {
    name = "port-443"
    port = 443
  }

  # ---------------------------------------------------------------------------
  # TLS policy — TLS 1.2 minimum, modern cipher suites
  # ---------------------------------------------------------------------------
  ssl_policy {
    policy_type = "Predefined"
    policy_name = "AppGwSslPolicy20220101S"
  }

  # ---------------------------------------------------------------------------
  # TLS certificate — sourced from Key Vault via managed identity (no inline cert)
  # Upload the certificate to Key Vault before running terraform apply.
  # ---------------------------------------------------------------------------
  ssl_certificate {
    name                = var.certificate_name
    key_vault_secret_id = local.kv_cert_secret_id
  }

  # ---------------------------------------------------------------------------
  # Backend pool — 2 Linux VM private IPs
  # ---------------------------------------------------------------------------
  backend_address_pool {
    name         = "be-pool"
    ip_addresses = local.backend_ips
  }

  # ---------------------------------------------------------------------------
  # Backend HTTP settings — HTTP or HTTPS depending on enable_e2e_tls
  # ---------------------------------------------------------------------------
  backend_http_settings {
    name                  = "be-settings"
    cookie_based_affinity = "Disabled"
    port                  = local.backend_port
    protocol              = local.backend_protocol
    request_timeout       = 30
    probe_name            = "health-probe"
  }

  # ---------------------------------------------------------------------------
  # Custom health probe
  # ---------------------------------------------------------------------------
  probe {
    name                = "health-probe"
    protocol            = local.backend_protocol
    path                = "/"
    host                = "127.0.0.1"
    interval            = 30
    timeout             = 20
    unhealthy_threshold = 3

    match {
      status_code = ["200-399"]
    }
  }

  # ---------------------------------------------------------------------------
  # HTTP listener — port 80, used only for redirect to HTTPS
  # ---------------------------------------------------------------------------
  http_listener {
    name                           = "listener-http"
    frontend_ip_configuration_name = "feip-public"
    frontend_port_name             = "port-80"
    protocol                       = "Http"
  }

  # ---------------------------------------------------------------------------
  # HTTPS listener(s) — single-site (default) or multi-site (feature flag)
  # ---------------------------------------------------------------------------
  dynamic "http_listener" {
    for_each = local.effective_hostnames
    content {
      name                           = var.enable_multi_site ? "listener-https-${replace(http_listener.value, ".", "-")}" : "listener-https-default"
      frontend_ip_configuration_name = "feip-public"
      frontend_port_name             = "port-443"
      protocol                       = "Https"
      ssl_certificate_name           = var.certificate_name
      host_name                      = var.enable_multi_site ? http_listener.value : null
      require_sni                    = var.enable_multi_site
    }
  }

  # ---------------------------------------------------------------------------
  # Redirect: HTTP → HTTPS (always active)
  # ---------------------------------------------------------------------------
  redirect_configuration {
    name                 = "redirect-to-https"
    redirect_type        = "Permanent"
    target_listener_name = var.enable_multi_site ? "listener-https-${replace(var.hostnames[0], ".", "-")}" : "listener-https-default"
    include_path         = true
    include_query_string = true
  }

  request_routing_rule {
    name                        = "rule-http-redirect"
    rule_type                   = "Basic"
    http_listener_name          = "listener-http"
    redirect_configuration_name = "redirect-to-https"
    priority                    = 100
  }

  # ---------------------------------------------------------------------------
  # HTTPS routing rule(s) — single or per-hostname when multi-site is on
  # ---------------------------------------------------------------------------
  dynamic "request_routing_rule" {
    for_each = local.effective_hostnames
    content {
      name                       = var.enable_multi_site ? "rule-https-${replace(request_routing_rule.value, ".", "-")}" : "rule-https-default"
      rule_type                  = "Basic"
      http_listener_name         = var.enable_multi_site ? "listener-https-${replace(request_routing_rule.value, ".", "-")}" : "listener-https-default"
      backend_address_pool_name  = "be-pool"
      backend_http_settings_name = "be-settings"
      priority                   = 200 + index(local.effective_hostnames, request_routing_rule.value)
    }
  }

  tags = local.tags

  depends_on = [
    azurerm_role_assignment.appgw_kv_cert_user,
    azurerm_subnet_network_security_group_association.appgw,
  ]
}
