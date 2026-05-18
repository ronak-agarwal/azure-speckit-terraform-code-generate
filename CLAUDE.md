# test Development Guidelines

Auto-generated from all feature plans. Last updated: 2026-05-18

## Active Technologies



## Project Structure

```text
src/
tests/

# FOR INFRASTRUCTURE PROJECTS:
# Place Terraform files (.tf) in iac/ directory at repository root:
#   iac/*.tf - Main infrastructure definitions
#   iac/terraform.tfvars.* - Environment-specific variables
#   iac/modules/ - Optional reusable modules
```

## Commands

# Add commands for 

# Terraform commands:
# - terraform init: Initialize backend and download providers
# - terraform validate: Check syntax and configuration validity
# - terraform fmt: Format code to canonical style
# - terraform plan -var-file=terraform.tfvars.dev: Preview changes for dev environment
# - terraform apply -var-file=terraform.tfvars.dev: Apply changes to dev environment
# - tflint: Lint Terraform code for best practices and errors

## Code Style

General: Follow standard conventions

## Recent Changes



<!-- MANUAL ADDITIONS START -->
<!-- MANUAL ADDITIONS END -->
