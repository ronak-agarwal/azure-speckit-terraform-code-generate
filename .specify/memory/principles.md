<!-- SYNC IMPACT REPORT
Version Change: N/A → 1.0.0 (initial creation)
Modified Principles: N/A
Added Sections:
  - Cloud Architecture Principles: Design for Simplicity, Secure by Default
  - IaC Code Principles: Leverage Azure Verified Modules, Validate Every Change, Write Secure Code
  - Implementation Approaches: Baseline-First Development, Cost-Conscious Resource Sizing
  - Governance
Templates Requiring Updates:
  ✅ .specify/templates/plan-template.md — Principles Check section is dynamic; reads from this file at runtime. No update needed.
  ✅ .specify/templates/spec-template.md — Cloud-agnostic; cost constraints and security sections align with principles. No update needed.
  ✅ .specify/templates/tasks-template.md — Structure and path conventions are IaC-tool agnostic. Sample tasks in HTML comments are illustrative only. No update needed.
  ✅ .claude/commands/iac.*.md — Command files reference memory/principles.md dynamically; no hardcoded principle names. No update needed.
Follow-up TODOs: None. PROJECT_NAME resolved to "Azure Development Infrastructure" — update if this file is adopted by a named project.
-->

# Azure Development Infrastructure Principles

## Cloud Architecture Principles

### Design for Simplicity

Development environments exist to enable fast iteration, not to demonstrate architectural
maturity. Complexity added here becomes friction — slowing experimentation and inflating
costs without delivering business value.

**Baseline** (this environment): Single-zone deployment, smallest viable resource sizes,
no redundancy or high availability. Avoid managed observability services, CDN, or
multi-region configurations unless specifically testing those features. A flat, minimal
resource set is preferred over layered abstraction.

**Enhanced** (future environments): Reserved for staging and production where reliability
and scale requirements justify added complexity. This environment never upgrades to
Enhanced without an explicit, documented business or technical requirement.

### Secure by Default

Development infrastructure is where security habits form. Weak controls here normalize
bad patterns that migrate to production. Baseline security costs nothing and prevents
the most common mistakes.

**Baseline** (this environment): No hardcoded credentials or secrets in Terraform code
or variable defaults. Encryption in transit enforced for all service endpoints. Network
access restricted — no 0.0.0.0/0 ingress without documented justification. All service
principals and managed identities scoped to the minimum permissions required.

**Enhanced** (future environments): Encryption at rest for all data stores, private
endpoints, Azure Policy compliance gates, Microsoft Defender for Cloud integration, and
full audit logging. Not required for this development environment.

## IaC Code Principles

### Leverage Azure Verified Modules

Direct resource definitions for common Azure building blocks are error-prone and miss
hardened defaults. Azure Verified Modules (AVM) encode Microsoft's proven practices and
reduce the surface area for misconfiguration.

Use AVM modules from the Azure Verified Modules registry (aka.ms/avm) as the first
choice for any resource type they cover. Fall back to direct `azurerm` resource
definitions only when no suitable AVM module exists or when the module interface cannot
satisfy a specific constraint — the reason MUST be documented in a code comment.

### Validate Every Change

Unvalidated IaC accumulates silent drift and syntax errors that compound over time.
Lightweight automated checks at the point of change catch problems before they block
progress.

MUST run before any commit: `terraform fmt` (formatting consistency),
`terraform validate` (syntax and type correctness), and `terraform plan` (dry-run
against real or empty state). Static analysis with `checkov` or `tfsec` is encouraged
but optional in this development environment.

### Write Secure Code

Sensitive values in state files, overly permissive role assignments, and missing
encryption defaults are the most common IaC security failures. These habits must be
correct from the first line of code.

Never pass secrets via variable defaults or hardcode them in `.tf` files. Mark all
sensitive variables with `sensitive = true`. Use Azure Key Vault references or
environment-level secret injection for runtime credentials. Scope all role assignments
to the minimum required permissions and prefer managed identities over service principal
keys where the platform supports it.

## Implementation Approaches

### Baseline-First Development

The default for this environment is the simplest configuration that satisfies the
requirement. Complexity beyond the baseline must be justified by a specific, present
technical or business need — not by anticipated future requirements.

**Decision framework**: Start with single-zone, smallest-SKU deployments. Upgrade a
specific component only when a concrete constraint demands it (e.g., a test requiring
data persistence across restarts justifies remote state; a multi-service integration
test justifies private networking). Document the reason as an inline code comment so
reviewers understand the deviation.

### Cost-Conscious Resource Sizing

Development infrastructure should cost as little as possible. Over-provisioned or
persistently running resources burn budget without delivering value.

Use the smallest SKU or consumption tier that satisfies the workload. Prefer burstable
VMs (B-series) and pay-as-you-go services over reserved capacity. Tag all resources
with `environment = "dev"` to enable cost attribution and filtering. Destroy or
deallocate resources when not actively in use — do not leave them running overnight
or over weekends unless a specific workflow requires it.

## Governance

**Authority and Precedence**: These principles govern all infrastructure decisions for
this development environment. They take precedence over individual preferences and
tactical shortcuts. When in doubt, choose the simpler, more secure, and lower-cost
option.

**Compliance**: All Terraform code produced for this environment MUST satisfy the
Baseline tier of every applicable principle. Deviations require an inline comment
in the relevant `.tf` file explaining the constraint that forced the exception.

**Justification for Complexity**: Any configuration exceeding Baseline — additional
zones, premium SKUs, managed observability services, HA patterns — requires a
documented rationale added as a comment in the relevant `.tf` file.

**Deviation and Exception Process**: Exceptions are acknowledged inline in code and
summarized in the pull request description. Patterns of repeated exceptions are a
signal to revisit the principle, not to normalize the exception.

**Amendment and Evolution**: These principles evolve as the project grows or the
environment type changes. Amendments follow semantic versioning: MAJOR for removing
or redefining a principle, MINOR for adding a new principle or substantive guidance,
PATCH for clarification or wording fixes. All amendments update the Last Amended date.

**Relationship to Operational Guidance**: These principles state WHAT and WHY.
Day-to-day HOW — module versions, provider pin constraints, naming conventions —
lives in the plan and spec documents for each infrastructure deployment.

**Version**: 1.0.0 | **Ratified**: 2026-05-18 | **Last Amended**: 2026-05-18
