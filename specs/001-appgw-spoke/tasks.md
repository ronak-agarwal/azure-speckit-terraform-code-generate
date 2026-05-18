---
description: "Task list for Application-Layer Load Balancer with WAF in Spoke Network"
---

# Tasks: Application-Layer Load Balancer with WAF in Spoke Network

**Input**: Design documents from `/specs/001-appgw-spoke/`
**Prerequisites**: plan.md ✅, spec.md ✅

## Format: `[ID] [P?] Description`

- **[ID]**: Sequential task number (T001, T002, ...)
- **[P]**: Can run in parallel — different files, no dependencies on other [P] tasks in same phase
- **Description**: Clear action with exact file path

## Path Conventions

- **IaC files**: `iac/` at repository root
- **Terraform**: `iac/*.tf`, `iac/terraform.tfvars`, `iac/modules/`

---

## Phase 1: Setup

**Purpose**: IaC project initialization, provider and version constraints, variable
declarations, dev defaults.

- [x] T001 Create `iac/` directory structure per plan.md
- [x] T002 [P] Create `iac/versions.tf` — declare `required_version = "~> 1.15"` and
  `required_providers { azurerm = { source = "hashicorp/azurerm", version = "~> 4.0" } }`
- [x] T003 [P] Create `iac/provider.tf` — configure `azurerm` provider with
  `features {}` block and `subscription_id` from variable
- [x] T004 [P] Create `iac/variables.tf` — declare all input variables:
  `location` (string, default `"uksouth"`), `resource_group_name`, `vnet_name`,
  `vnet_resource_group`, `appgw_subnet_prefix`, `backend_subnet_prefix`,
  `enable_multi_site` (bool, default `false`), `hostnames` (list(string), default `[]`),
  `enable_e2e_tls` (bool, default `false`), `certificate_name`,
  `admin_username` (sensitive), `admin_ssh_public_key` (sensitive);
  mark sensitive variables with `sensitive = true`
- [x] T005 Create `iac/terraform.tfvars` — set dev defaults:
  `location = "uksouth"`, `resource_group_name`, `vnet_name`, `vnet_resource_group`,
  `appgw_subnet_prefix`, `backend_subnet_prefix`, `enable_multi_site = false`,
  `enable_e2e_tls = false`, `certificate_name`; omit sensitive vars (inject via
  `TF_VAR_*` env vars)
- [ ] T006 Run `terraform init` in `iac/` to initialize provider and download AVM modules
- [ ] T007 Run `terraform validate` in `iac/` — setup checkpoint

**Checkpoint**: Provider initialized, variables declared, dev defaults set.

---

## Phase 2: Network Tier

**Purpose**: Data source for pre-existing spoke VNet, AppGW and backend subnets,
NSGs with security rules, user-assigned managed identity. Blocks all compute resources.

**⚠️ CRITICAL**: Phase 2 MUST complete before any compute or Key Vault resources.

- [x] T008 Create `iac/data.tf` — add `data "azurerm_resource_group" "main"` and
  `data "azurerm_virtual_network" "spoke"` using `var.vnet_name` and
  `var.vnet_resource_group`; these are read-only lookups, the VNet is not managed here
- [x] T009 Create AppGW subnet (`snet-appgw`) in `iac/networking.tf` — use
  `azurerm_subnet`, reference `data.azurerm_virtual_network.spoke`, address prefix from
  `var.appgw_subnet_prefix` (/26 minimum); subnet must contain only AppGW resources
- [x] T010 Create backend subnet (`snet-backend`) in `iac/networking.tf` — use
  `azurerm_subnet`, reference same VNet data source, address prefix from
  `var.backend_subnet_prefix` (/28 minimum); private subnet, no public internet access
- [x] T011 Create NSG for AppGW subnet (`nsg-appgw`) using AVM module
  `Azure/avm-res-network-networksecuritygroup/azurerm = 0.5.1` in `iac/networking.tf`;
  rules: allow inbound 80 + 443 from Internet (priority 100, 110), allow inbound
  65200–65535 from GatewayManager (priority 120), deny all other inbound (priority 4096);
  allow outbound to backend subnet on 80 + 443 (priority 100)
- [x] T012 Create NSG for backend subnet (`nsg-backend`) using AVM module
  `Azure/avm-res-network-networksecuritygroup/azurerm = 0.5.1` in `iac/networking.tf`;
  rules: allow inbound from AppGW subnet CIDR on 80 + 443 (priority 100), allow inbound
  from AzureLoadBalancer (priority 110), deny all other inbound (priority 4096)
- [x] T013 Associate `nsg-appgw` with `snet-appgw` and `nsg-backend` with `snet-backend`
  using `azurerm_subnet_network_security_group_association` in `iac/networking.tf`
- [x] T014 [P] Create user-assigned managed identity (`id-appgw`) using
  `azurerm_user_assigned_identity` in `iac/identity.tf`; resource deployed to
  `var.location`; tag with `environment = "dev"`
- [ ] T015 Run `terraform validate` in `iac/` — network tier checkpoint

**Checkpoint**: Subnets provisioned, NSGs applied, managed identity created.
Compute and Key Vault resources can now be provisioned.

---

## Phase 3: Compute & Data Tier

**Purpose**: Key Vault (with RBAC), two Linux VMs, public IP, and Application Gateway
WAF_v2 with full listener, routing, and certificate configuration.

**Dependencies**: Requires Network Tier (Phase 2) complete.

- [x] T016 [P] Create Key Vault using AVM module
  `Azure/avm-res-keyvault-vault/azurerm = 0.10.2` in `iac/keyvault.tf`; SKU Standard,
  soft-delete enabled with 7-day retention, purge protection disabled (dev teardown),
  RBAC authorization model enabled, public network access allowed; then add
  `azurerm_role_assignment` resource assigning `Key Vault Certificate User` role to
  `azurerm_user_assigned_identity.appgw.principal_id` scoped to the Key Vault resource
  ID; tag with `environment = "dev"`
- [x] T017 [P] Create two Linux VMs using AVM module
  `Azure/avm-res-compute-virtualmachine/azurerm = 0.20.0` in `iac/compute.tf`;
  size `Standard_B2s`, OS Ubuntu Server 22.04 LTS Gen2, SSH public key auth
  (`var.admin_ssh_public_key`), password auth disabled, NIC in `snet-backend`,
  no public IP, OS disk `Standard_LRS` 30 GB; name both VMs with `dev` suffix and
  tag `environment = "dev"`
- [x] T018 [P] Create public IP (`pip-appgw`) using `azurerm_public_ip` in
  `iac/appgateway.tf`; SKU Standard, allocation Static, location `var.location`,
  tag `environment = "dev"`
- [x] T019 Create Application Gateway WAF_v2 using AVM module
  `Azure/avm-res-network-applicationgateway/azurerm = 0.5.2` in `iac/appgateway.tf`
  (after T016, T017, T018); configure:
  - SKU: WAF_v2, capacity min = 1, autoscale disabled
  - Frontend IP config referencing `pip-appgw` and `snet-appgw`
  - User-assigned managed identity: `azurerm_user_assigned_identity.appgw.id`
  - SSL certificate: reference Key Vault secret ID for `var.certificate_name` (no
    inline cert material)
  - TLS policy: predefined `AppGwSslPolicy20220101S` (TLS 1.2 minimum)
  - HTTP listener on port 80 → redirect rule to HTTPS (always active)
  - HTTPS listener(s) on port 443:
    - `var.enable_multi_site = false` → single listener (no hostname filter)
    - `var.enable_multi_site = true` → one listener per entry in `var.hostnames`
      (host-based routing to matching backend target)
  - Backend pool: NIC private IPs of both VMs from `iac/compute.tf`
  - Backend HTTP settings:
    - `var.enable_e2e_tls = false` → port 80, protocol HTTP
    - `var.enable_e2e_tls = true` → port 443, protocol HTTPS
  - Custom health probe: HTTP GET `/` on backend port, interval 30 s, threshold 3,
    timeout 20 s
  - WAF policy: OWASP rule set 3.2, detection mode
  - Tag `environment = "dev"`
- [ ] T020 Run `terraform validate` in `iac/` — compute/data tier checkpoint
- [ ] T021 Run `terraform plan -var-file=terraform.tfvars` in `iac/` and review output

**Checkpoint**: Application Gateway, VMs, and Key Vault defined. Full plan preview
reviewed with no unexpected changes.

---

## Phase 4: Outputs

**Purpose**: Expose key resource attributes for operational use and cross-stack
reference.

**Dependencies**: Requires Compute & Data Tier (Phase 3) complete.

- [x] T022 Create `iac/outputs.tf` — declare outputs:
  `appgw_public_ip` (AppGW frontend public IP address),
  `vm_private_ips` (list of both VM NIC private IPs),
  `keyvault_uri` (Key Vault vault URI for certificate upload reference),
  `appgw_id` (Application Gateway resource ID)

---

## Phase 5: Polish & Cross-Cutting Concerns

**Purpose**: Formatting, final validation, security scan, documentation.

- [x] T023 Run `terraform fmt -recursive` in `iac/` to format all `.tf` files to
  canonical style
- [ ] T024 Run `terraform validate` in `iac/` — final syntax and type check
- [ ] T025 [P] Run `checkov -d iac/` to scan for security misconfigurations; review
  any HIGH or CRITICAL findings and address before marking complete
- [x] T026 [P] Write `iac/README.md` — include: prerequisites (Terraform ~> 1.15,
  Azure CLI, contributor access on spoke subscription), required input variables and
  how to supply sensitive values via `TF_VAR_*`, step-by-step init/plan/apply sequence,
  how to enable multi-site or e2e TLS features, how to upload a certificate to Key Vault
  before apply
- [ ] T027 Run `terraform plan -var-file=terraform.tfvars` in `iac/` — final plan
  review; confirm zero unexpected diffs before declaring implementation complete

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: No dependencies — start immediately
- **Phase 2 (Network)**: Depends on Phase 1 — BLOCKS all compute and data resources
- **Phase 3 (Compute & Data)**: Depends on Phase 2 (subnets and identity must exist)
- **Phase 4 (Outputs)**: Depends on Phase 3 (resource IDs must be known)
- **Phase 5 (Polish)**: Depends on Phase 4

### Critical Sequencing Rules

- `snet-appgw` and `snet-backend` (T009, T010) MUST exist before T019 (AppGW)
- NSG associations (T013) MUST complete before T019 (AppGW references the subnet)
- `id-appgw` managed identity (T014) MUST exist before T016 (role assignment) and
  T019 (identity attached to AppGW)
- Key Vault + role assignment (T016) MUST complete before T019 (AppGW references
  Key Vault cert secret ID)
- Both VMs (T017) MUST be defined before T019 (AppGW backend pool references VM NIC IPs)
- Public IP (T018) MUST exist before T019 (AppGW frontend references pip-appgw)

### Parallel Opportunities

**Phase 1** (after T001): T002, T003, T004 can execute in parallel — each operates on
a different file with no inter-dependencies.

**Phase 2**: T014 (identity.tf) can run in parallel with T009–T013 (networking.tf) —
different files, no dependencies between them.

**Phase 3**: T016 (keyvault.tf), T017 (compute.tf), and T018 (first resource in
appgateway.tf) can run in parallel — different files, none depends on the others.
T019 must follow all three.

**Phase 5**: T025 (checkov) and T026 (README) can run in parallel — different
outputs, no conflicts.

### When Tasks CANNOT Be Parallel

- T009, T010, T011, T012, T013 all write to `iac/networking.tf` — execute sequentially
- T018 and T019 both write to `iac/appgateway.tf` — T019 must follow T018
- Validation checkpoints (T007, T015, T020, T024, T027) are always sequential gates

---

## Implementation Strategy

### Tier-by-Tier Code Generation

1. Complete Phase 1 (T001–T007): foundation files and `terraform init`
2. Complete Phase 2 (T008–T015): data source, subnets, NSGs, identity
3. **VALIDATE**: `terraform validate` at T015 before any compute resources
4. Complete Phase 3 in order: T016/T017/T018 in parallel → T019 → T020 → T021
5. Complete Phase 4 (T022): outputs
6. Complete Phase 5 (T023–T027): polish, scan, documentation, final plan

### Feature Flag Tasks

The two feature flags affect only T019 (AppGW configuration):

- `enable_multi_site`: use `dynamic "http_listener"` block iterating over
  `var.hostnames` when true; single listener block when false
- `enable_e2e_tls`: set backend HTTP settings `protocol = "Https"` and
  `port = 443` when true; `protocol = "Http"` and `port = 80` when false

Both flags default to `false` — the simplest path is fully functional without them.

---

## Notes

- `[P]` = safe to run in parallel (different files, no intra-phase dependency)
- Upload a TLS certificate to Key Vault **before** running `terraform apply` — the
  AppGW references it by name at provision time
- Sensitive variables (`admin_username`, `admin_ssh_public_key`) must be supplied via
  `TF_VAR_admin_username` and `TF_VAR_admin_ssh_public_key` environment variables;
  never set them in `terraform.tfvars`
- Commit `.terraform.lock.hcl` to source control; add `terraform.tfstate*`,
  `.terraform/`, and `*.tfvars` containing secrets to `.gitignore`
