provider "azurerm" {
  subscription_id = var.subscription_id

  features {
    key_vault {
      # Allow soft-deleted vaults to be purged on destroy in dev — speeds up teardown.
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}
