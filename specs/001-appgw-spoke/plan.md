# Architecture Plan: Application-Layer Load Balancer with WAF in Spoke Network

**Branch**: `001-appgw-spoke` | **Date**: 2026-05-18 | **Spec**: [spec.md](spec.md)
**Input**: Infrastructure specification from `/specs/001-appgw-spoke/spec.md`

**Note**: This template is filled in by the `/iac.plan` command. For deep research, module specs, and quickstart guide, run `/iac.enrichplan` after planning.

## Summary

Deploy an Azure Application Gateway WAF_v2 in a spoke subscription, routing external
HTTPS traffic to a fixed backend pool of two Linux VMs. TLS certificates are stored in
Azure Key Vault and referenced by the Application Gateway via a user-assigned managed
identity — no credentials in code. Multi-site (hostname-based) routing and end-to-end
TLS are feature-flagged via boolean input variables, defaulting to off. The deployment
references a pre-existing spoke VNet via data source and provisions two new subnets
(AppGW /26 and backend /28) within it. All resources deploy to `var.location`
(default: `"uksouth"`).

## Technical Context

**Cloud Provider**: Azure
**IaC Tool**: Terraform 1.15.3
**Provider Versions**: azurerm ~> 4.0 (pinned: = 4.73.0 in `.terraform.lock.hcl`)
**Module Versions** (exact pins — modules are NOT captured in `.terraform.lock.hcl`):

| Module | Registry Path | Version |
|--------|--------------|---------|
| Application Gateway | `Azure/avm-res-network-applicationgateway/azurerm` | = 0.5.2 |
| Key Vault | `Azure/avm-res-keyvault-vault/azurerm` | = 0.10.2 |
| Virtual Machine | `Azure/avm-res-compute-virtualmachine/azurerm` | = 0.20.0 |
| Network Security Group | `Azure/avm-res-network-networksecuritygroup/azurerm` | = 0.5.1 |

**Curated Modules**: Azure Verified Modules (AVM)
**State Backend**: Local (dev per Baseline-First Development approach; upgrade to
Azure Blob Storage if team collaboration is required)
**Environment Strategy**: Single `terraform.tfvars` file (dev only)
**Testing**: N/A
**Security Scanning**: checkov (optional for dev per principles)
**Cost Estimation**: N/A
**Target Environments**: dev
**Compliance**: N/A

## Principles Check

### Design for Simplicity ✅

- Single-zone deployment — no zone-redundancy, no multi-region
- Application Gateway min_capacity = 1, no autoscaling configured
- Standard_B2s VMs (burstable, smallest viable for a web workload)
- Local Terraform state (no remote backend overhead for dev)
- Feature flags keep multi-site and e2e TLS off by default

**Complexity justification (Baseline exception)**:

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|--------------------------------------|
| WAF_v2 SKU | Security principle requires WAF to be enabled | Standard_v2 SKU does not support WAF; WAF_v2 is the only platform SKU that enables web application firewall — no cheaper WAF-capable option exists |

### Secure by Default ✅

- User-assigned managed identity → Key Vault Certificate User RBAC role (no shared
  access keys or secrets in code)
- TLS 1.2 minimum via predefined policy `AppGwSslPolicy20220101S`
- NSG on AppGW subnet: allows 80/443 from Internet + GatewayManager 65200-65535 only
- NSG on backend subnet: allows inbound from AppGW subnet only (no direct internet)
- WAF deployed in detection mode (OWASP 3.2 rule set)
- All sensitive Terraform variables marked `sensitive = true`
- VMs: SSH key auth only, no passwords, no public IPs

### Leverage Azure Verified Modules ✅

AVM modules used for all four major resource types: Application Gateway, Key Vault,
Virtual Machine, and Network Security Group. Direct `azurerm` resources used only for
simple single-resource types (public IP, subnet, managed identity, role assignment)
where an AVM module would add overhead without benefit.

### Validate Every Change ✅

Gate before every commit: `terraform fmt -check`, `terraform validate`,
`terraform plan -var-file=terraform.tfvars`.

### Write Secure Code ✅

- Certificate referenced via Key Vault secret ID (never inline in AppGW config)
- `admin_ssh_public_key` and any sensitive variables declared `sensitive = true`
- Role assignment scoped to Key Vault resource, not subscription
- No wildcard IAM assignments

### Baseline-First Development ✅

Minimum viable configuration throughout: single zone, minimum AppGW capacity, local
state, public Key Vault endpoint (secured via RBAC — sufficient for dev Baseline).

### Cost-Conscious Resource Sizing ✅

- AppGW WAF_v2 min_capacity = 1 (no pre-provisioned capacity units beyond baseline)
- Standard_B2s VMs (~£15/month each in UK South at pay-as-you-go)
- No reserved instances, no zone-redundancy overhead
- `environment = "dev"` tag on all resources for cost filtering

## Infrastructure Architecture

### Compute Resources

**Application Gateway (WAF_v2)**
- Module: `Azure/avm-res-network-applicationgateway/azurerm` = 0.5.2
- SKU: WAF_v2 (required for WAF capability)
- Capacity: min_capacity = 1, autoscale = false (Baseline)
- Frontend: Public IP, Standard SKU, Static allocation
- Listeners:
  - Default: single HTTPS listener on port 443 (`var.enable_multi_site = false`)
  - Multi-site: one HTTPS listener per hostname in `var.hostnames` when
    `var.enable_multi_site = true`
  - HTTP port 80 listener → redirect rule to HTTPS (always active)
- Backend pool: 2 VM NIC private IPs
- Backend HTTP settings:
  - Port 80, protocol HTTP when `var.enable_e2e_tls = false`
  - Port 443, protocol HTTPS when `var.enable_e2e_tls = true`
- Health probe: HTTP GET `/` on backend port, interval 30s, threshold 3
- WAF policy: OWASP 3.2, detection mode
- SSL certificate: referenced from Key Vault via managed identity
- TLS policy: `AppGwSslPolicy20220101S` (TLS 1.2 minimum, modern cipher suites)

**Backend Virtual Machines (×2)**
- Module: `Azure/avm-res-compute-virtualmachine/azurerm` = 0.20.0
- Size: Standard_B2s
- OS: Ubuntu 22.04 LTS (latest patch, Gen2)
- Authentication: SSH public key (`var.admin_ssh_public_key`), password auth disabled
- NIC: single NIC in backend subnet, no public IP
- OS disk: Standard_LRS, 30 GB
- Purpose: serve HTTP/HTTPS traffic for health probe and workload validation

### Data Storage

**Azure Key Vault**
- Module: `Azure/avm-res-keyvault-vault/azurerm` = 0.10.2
- SKU: Standard
- Soft-delete: enabled, retention = 7 days (dev minimum)
- Purge protection: disabled (dev — enables faster resource teardown)
- Network access: public endpoint enabled (dev Baseline); access controlled via
  RBAC rather than network firewall for simplicity
- Holds: TLS certificate(s) referenced by Application Gateway listener(s)
- RBAC: Key Vault Certificate User role assigned to the user-assigned managed identity

### Networking

**Pre-existing Spoke VNet** (data source — not managed by this deployment)
```hcl
data "azurerm_virtual_network" "spoke" {
  name                = var.vnet_name
  resource_group_name = var.vnet_resource_group
}
```

**Subnets** (provisioned within the pre-existing VNet)

| Subnet | Purpose | CIDR variable | Constraint |
|--------|---------|--------------|------------|
| `snet-appgw` | Application Gateway only | `var.appgw_subnet_prefix` | /26 minimum; no other resources |
| `snet-backend` | Linux VMs | `var.backend_subnet_prefix` | /28 minimum; private only |

**Network Security Groups**
- Module: `Azure/avm-res-network-networksecuritygroup/azurerm` = 0.5.1

AppGW subnet NSG (`nsg-appgw`):

| Priority | Direction | Source | Destination | Ports | Action |
|----------|-----------|--------|-------------|-------|--------|
| 100 | Inbound | Internet | * | 80, 443 | Allow |
| 110 | Inbound | GatewayManager | * | 65200-65535 | Allow |
| 4096 | Inbound | * | * | * | Deny |
| 100 | Outbound | * | backend subnet | 80, 443 | Allow |

Backend subnet NSG (`nsg-backend`):

| Priority | Direction | Source | Destination | Ports | Action |
|----------|-----------|--------|-------------|-------|--------|
| 100 | Inbound | AppGW subnet | * | 80, 443 | Allow |
| 110 | Inbound | AzureLoadBalancer | * | * | Allow |
| 4096 | Inbound | * | * | * | Deny |

### Security

**User-Assigned Managed Identity**
- Resource: `azurerm_user_assigned_identity` (single resource, no AVM overhead)
- Assigned to: Application Gateway
- Role assignment: `Key Vault Certificate User` scoped to the Key Vault resource ID

**TLS Policy**
- Predefined policy name: `AppGwSslPolicy20220101S`
- Minimum TLS version: 1.2
- Cipher suites: modern set (TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
  TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256)

**Certificate Flow**
```
Key Vault (cert stored) → identity secret access → AppGW listener references
Key Vault secret ID → no cert material in .tf files or state (secret ID only)
```

**VM SSH Access**
- Admin username: `var.admin_username` (sensitive)
- Auth: `var.admin_ssh_public_key` (sensitive) — password auth disabled at OS level

### Environment Configuration

Single environment (dev). All environment-specific values in `iac/terraform.tfvars`:

```hcl
# iac/terraform.tfvars  (dev defaults)
location            = "uksouth"
resource_group_name = "rg-appgw-spoke-dev"
vnet_name           = "<existing-spoke-vnet-name>"
vnet_resource_group = "<vnet-resource-group>"
appgw_subnet_prefix = "10.x.x.0/26"   # update to match spoke address space
backend_subnet_prefix = "10.x.x.64/28" # update to match spoke address space
enable_multi_site   = false
enable_e2e_tls      = false
certificate_name    = "appgw-tls-cert"
admin_username      = "azureadmin"
# admin_ssh_public_key — set via TF_VAR_admin_ssh_public_key env var (sensitive)
```

Key variable declarations in `iac/variables.tf` (all region-related):
```hcl
variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "uksouth"
}
```

All other region-sensitive resources (public IP, subnets, VMs, AppGW, Key Vault)
reference `var.location` — no hardcoded region strings in resource blocks.

### Complexity Level

**Baseline** — development environment.

Rationale: single-zone deployment, minimum AppGW capacity unit, burstable VMs, local
state, public Key Vault endpoint secured by RBAC. The only Baseline exception is the
mandatory WAF_v2 SKU, which is justified in the Principles Check above.

### State Management

**Local state** (dev Baseline per principles).

- State file: `iac/terraform.tfstate` (gitignored)
- No locking mechanism (solo dev usage assumed)
- Backup: manual or via git-ignored local copy

Upgrade path if team collaboration is required:
- Backend: Azure Blob Storage container in a shared storage account
- Locking: native Azure Blob lease mechanism (built into azurerm backend)
- No code changes required — only `backend.tf` and `terraform init -migrate-state`

## Project Structure

### Documentation (this infrastructure)

```text
specs/001-appgw-spoke/
├── spec.md              # Infrastructure specification
├── plan.md              # This file — architecture plan
├── checklists/
│   └── requirements.md  # Specification quality checklist
│
│   # Optional enrichment artifacts (run /iac.enrichplan if needed):
├── research.md          # Deep research: Well-Architected, module configs
├── architecture.md      # Detailed architecture design
├── modules.md           # Module input/output specifications
└── quickstart.md        # Step-by-step provisioning guide
```

### Source Code (repository root)

```text
iac/
├── versions.tf              # terraform + azurerm version constraints
├── provider.tf              # azurerm provider block
├── variables.tf             # all input variable declarations
├── data.tf                  # data source: existing spoke VNet
├── networking.tf            # subnets (appgw + backend) + NSG associations
├── identity.tf              # user-assigned managed identity + KV role assignment
├── keyvault.tf              # Azure Key Vault (AVM)
├── compute.tf               # 2x Linux VMs (AVM)
├── appgateway.tf            # Application Gateway WAF_v2 + public IP (AVM)
├── outputs.tf               # AppGW public IP, VM private IPs, KV URI
├── terraform.tfvars         # dev defaults (location = "uksouth", etc.)
├── .terraform.lock.hcl      # provider version lock (committed to source control)
└── README.md                # provisioning instructions
```

**Structure Decision**: Option 2 (Terraform Infrastructure, organized by resource
concern). Resource count and feature-flag logic across AppGW, Key Vault, VMs, and
networking warrants file separation over a single `main.tf`. No custom modules
directory needed — AVM modules handle reuse.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|--------------------------------------|
| WAF_v2 SKU | Security principle: WAF MUST be enabled (FR-002, Secure by Default) | Standard_v2 SKU does not support web application firewall; no cheaper WAF-capable SKU exists on the Azure Application Gateway platform |
