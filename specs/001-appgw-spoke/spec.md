# Infrastructure Specification: Application-Layer Load Balancer with WAF in Spoke Network

**Spec ID**: `001-appgw-spoke`
**Created**: 2026-05-18
**Status**: Draft
**Input**: User description: "Deploy Azure Application Gateway in a spoke subscription, following all security best practices, with an option to configure multi-site front-end and end to end TLS, backend pool is 2 linux VMs, and use KeyVault to manage certificates. Use Terraform and Azure verified modules."

## Executive Summary

This specification defines the infrastructure requirements for an application-layer load
balancer with web application firewall capabilities, deployed in a spoke virtual network
within a dedicated subscription. The load balancer routes external HTTPS traffic to a
fixed backend pool of two Linux virtual compute instances. Multi-site virtual hosting
and end-to-end TLS are optionally configurable via input variables. All TLS certificates
are sourced from a centralized certificate management service, accessed via a
platform-managed service identity — no credentials are embedded in code.

## Problem Statement

### Current State

No application delivery infrastructure exists in the spoke subscription. External
traffic has no managed entry point, no TLS termination, and no web application firewall
protection for backend workloads. Certificates are managed manually with no central
store.

### Desired State

A secure, centrally managed application delivery layer that terminates or passes through
TLS, optionally routes traffic based on hostname, and enforces web application firewall
policies before requests reach backend compute instances. Certificates are stored and
rotated centrally without requiring infrastructure code changes.

### Business Impact

Enables secure external access to applications hosted on Linux compute instances in the
spoke environment. Centralizing certificate management reduces operational overhead and
eliminates manual certificate handling. Web application firewall protection reduces
exposure to common web vulnerabilities from day one.

## Infrastructure Requirements

### Functional Requirements

- **FR-001**: Infrastructure MUST provide an application-layer load balancer with
  support for HTTP and HTTPS listeners
- **FR-002**: Infrastructure MUST include a web application firewall attached to the
  load balancer, deployed in detection mode
- **FR-003**: Infrastructure MUST support configurable multi-site virtual hosting
  (host-based routing to different backend targets) as an optional feature, toggled via
  an input variable (default: disabled)
- **FR-004**: Infrastructure MUST support configurable end-to-end TLS encryption
  between the load balancer and backend compute instances as an optional feature,
  toggled via an input variable (default: disabled)
- **FR-005**: Infrastructure MUST redirect HTTP (port 80) requests to HTTPS (port 443)
  by default
- **FR-006**: Infrastructure MUST provision a centralized certificate and secrets
  management service to store TLS certificates referenced by the load balancer
- **FR-007**: Infrastructure MUST assign a platform-managed service identity to the
  load balancer with read-only access to certificates in the secrets management service;
  no shared credentials or access keys permitted
- **FR-008**: Infrastructure MUST provision a backend pool of exactly two Linux virtual
  compute instances
- **FR-009**: Infrastructure MUST place the load balancer in a dedicated network
  segment; that segment MUST be sized at /26 or larger and contain no other resource
  types
- **FR-010**: Infrastructure MUST place backend compute instances in a separate private
  network segment with no direct inbound access from the public internet
- **FR-011**: Infrastructure MUST apply network security rules to the load balancer
  segment permitting inbound internet traffic on ports 80 and 443 only, plus the
  load balancer management port range required by the platform
- **FR-012**: Infrastructure MUST apply network security rules to the backend segment
  permitting inbound traffic from the load balancer segment only (no direct public
  inbound rules)
- **FR-013**: Infrastructure MUST configure custom health probes on the load balancer
  to verify backend instance availability before routing traffic to them
- **FR-014**: Infrastructure MUST enforce a minimum TLS protocol version of 1.2 on all
  HTTPS listeners (TLS 1.0 and 1.1 MUST be disabled)
- **FR-015**: Infrastructure MUST reference a pre-existing virtual private network by
  name or resource identifier using read-only data source lookups; the virtual network
  and its address space are NOT managed by this deployment. Required subnet CIDRs
  (load balancer segment /26+ and backend segment) MUST be provided as input variables
  and created within the pre-existing virtual network.

### Non-Functional Requirements

#### Performance

- Load balancer configured with minimum viable capacity for development traffic;
  no pre-provisioned scaling units beyond the platform baseline
- Backend compute instances use the smallest burstable SKU that supports a basic web
  server workload

#### Availability

- Single-zone deployment acceptable for this development environment
- No high-availability or zone-redundancy required
- Target: best-effort availability (99% or better over a 30-day window)

#### Security

- No hardcoded credentials, passwords, private keys, or certificate material anywhere
  in infrastructure code or variable defaults
- TLS 1.2 minimum enforced on all HTTPS listeners
- Web application firewall enabled and attached to the load balancer at all times
- Service identity used exclusively for certificate retrieval (no shared access keys)
- Network security rules restrict public internet access to ports 80 and 443 on the
  load balancer segment
- Backend compute instances not reachable directly from the public internet

#### Scalability

- Fixed capacity — no auto-scaling required for this development environment
- Backend pool size fixed at 2 instances

## Service Level Objectives (SLOs)

- **Availability**: 99% uptime over a 30-day rolling window (development-appropriate)
- **Backend Health**: Both backend instances report healthy to load balancer health
  probes under normal operating conditions
- **Security Posture**: Zero HIGH or CRITICAL findings in static security analysis of
  all infrastructure code at time of delivery

## Cost Constraints

### Budget

Development environment — minimize cost. No reserved capacity. Use smallest viable
SKUs and pay-as-you-go tiers for all resources.

### Cost Optimization

- Load balancer: minimum capacity unit configuration (no pre-provisioned scaling units)
- Compute instances: smallest burstable SKU sufficient for a development web workload
- No zone-redundancy — single instance or smallest supported tier
- All resources tagged `environment = "dev"` for cost attribution and filtering
- Destroy or deallocate resources when not actively in use

## Success Criteria

### Code Validation

- [ ] Infrastructure code passes syntax validation and type-checking without errors
- [ ] All files formatted consistently per IaC tool standards (no formatting diff)
- [ ] No hardcoded credentials, private keys, or certificate material in any file
- [ ] All provisioned resources carry the `environment = "dev"` tag

### Security Validation

- [ ] Zero HIGH or CRITICAL findings in static security scan of infrastructure code
- [ ] Web application firewall is enabled and attached to the load balancer
- [ ] Service identity (not shared credentials) confirmed as the only mechanism for
  certificate access from the secrets management service
- [ ] Network security rules verified: public internet access on the load balancer
  segment is restricted to ports 80 and 443 only
- [ ] Backend segment has no direct inbound rules permitting public internet access
- [ ] TLS 1.0 and TLS 1.1 policies are absent; TLS 1.2 minimum confirmed

### Functional Validation

- [ ] HTTPS listener accepts a connection and returns a response from the backend pool
- [ ] HTTP request to port 80 is redirected to HTTPS (HTTP 301 confirmed)
- [ ] Certificate is sourced from the centralized secrets management service (not
  inline in load balancer configuration)
- [ ] Both backend compute instances are reported healthy by load balancer health probes
- [ ] When multi-site feature is enabled: traffic is routed to the correct backend
  target based on the HTTP Host header
- [ ] When end-to-end TLS feature is enabled: traffic between load balancer and backend
  instances is encrypted (no plaintext backend connection)

### Operational Validation

- [ ] Infrastructure can be fully destroyed and re-provisioned from code without manual
  intervention (no orphaned resources)
- [ ] Certificate rotation in the secrets management service does not require any change
  to infrastructure code or re-deployment of the load balancer

## Assumptions

- Development environment: single-region, single-zone, no high availability
- Self-signed or development certificates are acceptable for TLS in this environment;
  production would require certificates issued by a trusted Certificate Authority
- Backend compute instances run a basic HTTP/HTTPS server for health probe validation;
  application deployment is out of scope
- Multi-site and end-to-end TLS features are controlled by boolean Terraform input
  variables; both default to `false` for the simplest initial deployment
- Web application firewall is deployed in detection mode (not prevention) for
  development; prevention mode is a production concern
- The spoke subscription already exists and the provisioning identity has sufficient
  permissions to create networking, compute, load balancer, and secrets management
  resources
- The spoke virtual private network is pre-existing; its name, resource group, and
  address space are provided as Terraform input variables — the VNet itself is not
  managed by this deployment
- Subnets for the load balancer and backend instances will be created within the
  pre-existing VNet; the caller provides the desired CIDR ranges as inputs
- No hub firewall, route table, or UDR constraints are assumed; if hub-spoke routing
  policies apply they will be captured in the plan

## Out of Scope

- Application code deployment to backend compute instances
- DNS zone management and custom domain registration
- Hub virtual network configuration or network peering setup
- Certificate issuance from a public Certificate Authority
- CI/CD pipeline for infrastructure deployment
- Monitoring dashboards, alerting, and log aggregation beyond load balancer health
  probes
