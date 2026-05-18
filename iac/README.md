# Application Gateway WAF_v2 — Spoke Deployment

Terraform code deploying an Azure Application Gateway WAF_v2 in a spoke subscription,
with two Linux backend VMs and Key Vault certificate management.

## Architecture

```
Internet → pip-appgw (Standard Static)
         → snet-appgw (/26, nsg-appgw)
         → Application Gateway WAF_v2
              WAF: OWASP 3.2, Detection mode
              TLS: AppGwSslPolicy20220101S (min TLS 1.2)
              Cert: Key Vault (via managed identity)
         → snet-backend (/28, nsg-backend)
         → vm-backend-01, vm-backend-02 (Standard_B2s, Ubuntu 22.04)
```

The spoke VNet is **pre-existing** — referenced via data source, not managed here.

## Prerequisites

| Requirement | Detail |
|-------------|--------|
| Terraform | ~> 1.15 |
| Azure CLI | Authenticated (`az login`) |
| Subscription access | Contributor on the spoke subscription |
| Spoke VNet | Pre-existing; update `vnet_name` + `vnet_resource_group` in `terraform.tfvars` |
| TLS certificate | Uploaded to Key Vault **before** `terraform apply` (see below) |

## Required Input Variables

Update `terraform.tfvars` with your environment values:

| Variable | Description |
|----------|-------------|
| `vnet_name` | Name of the pre-existing spoke VNet |
| `vnet_resource_group` | Resource group of the spoke VNet |
| `appgw_subnet_prefix` | CIDR for AppGW subnet (/26 min) within the VNet |
| `backend_subnet_prefix` | CIDR for backend subnet (/28 min) within the VNet |
| `certificate_name` | Name of the cert object in Key Vault |

## Sensitive Variables — Environment Variables Only

Never set these in `terraform.tfvars`. Export before running Terraform:

```bash
export TF_VAR_subscription_id="<your-spoke-subscription-id>"
export TF_VAR_admin_username="azureadmin"
export TF_VAR_admin_ssh_public_key="$(cat ~/.ssh/id_rsa.pub)"
```

## Provisioning Steps

### 1 — Upload TLS Certificate to Key Vault

The Application Gateway references the certificate at provision time. Upload it first:

```bash
# After terraform apply creates the Key Vault (or if KV pre-exists):
az keyvault certificate import \
  --vault-name "<appgw-dev-kv>" \
  --name "appgw-tls-cert" \
  --file "./cert.pfx" \
  --password "<pfx-password>"
```

For dev/test, generate a self-signed certificate:

```bash
openssl req -x509 -newkey rsa:2048 -keyout key.pem -out cert.pem -days 365 -nodes \
  -subj "/CN=dev.example.local"
openssl pkcs12 -export -out cert.pfx -inkey key.pem -in cert.pem -passout pass:changeme
```

### 2 — Initialise

```bash
cd iac/
terraform init
```

### 3 — Preview

```bash
terraform plan -var-file=terraform.tfvars
```

Review the plan output. Confirm the AppGW, VMs, Key Vault, subnets, and NSGs are
all being created with expected configuration.

### 4 — Apply

```bash
terraform apply -var-file=terraform.tfvars
```

### 5 — Verify

```bash
# Get the public IP
terraform output appgw_public_ip

# Test HTTPS (use -k for self-signed certs in dev)
curl -k https://<appgw_public_ip>/

# Test HTTP → HTTPS redirect
curl -v http://<appgw_public_ip>/
# Expect: HTTP 301 redirect to https://
```

## Feature Flags

Both flags default to `false`. Enable by updating `terraform.tfvars` and re-applying.

### Multi-Site Routing

Routes HTTPS traffic by `Host` header to different backend targets.

```hcl
# terraform.tfvars
enable_multi_site = true
hostnames         = ["app1.example.com", "app2.example.com"]
```

### End-to-End TLS

Encrypts traffic between Application Gateway and backend VMs (port 443).

```hcl
# terraform.tfvars
enable_e2e_tls = true
```

When enabled, backend VMs must serve HTTPS on port 443. Install a certificate on the
VMs and update the health probe to use HTTPS.

## Key Vault Name Uniqueness

Azure Key Vault names must be **globally unique** (3–24 alphanumeric + hyphens).
The name is derived from `var.name_prefix`: `"${var.name_prefix}-kv"`.
If the default `appgw-dev-kv` is taken, set a unique `name_prefix` in `terraform.tfvars`.

## Destroy

```bash
terraform destroy -var-file=terraform.tfvars
```

The provider is configured with `purge_soft_delete_on_destroy = true` so the Key Vault
is fully purged on destroy, avoiding name conflicts on re-deploy.

## Module Versions

| Module | Version |
|--------|---------|
| `Azure/avm-res-network-networksecuritygroup/azurerm` | = 0.5.1 |
| `Azure/avm-res-keyvault-vault/azurerm` | = 0.10.2 |
| `Azure/avm-res-compute-virtualmachine/azurerm` | = 0.20.0 |
