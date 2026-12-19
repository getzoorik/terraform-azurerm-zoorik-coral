locals {
  guard_host        = var.guard_registry == null ? null : split("/", trim(lower(trimspace(var.guard_registry)), "/"))[0]
  guard_description = "Zoorik Guard for ${local.cluster_id}"
  pull_registries   = var.guard_enabled ? { for host, id in var.app_registries : host => id if host != local.guard_host } : {}

  cluster_reader_role_definition_id = var.cluster_reader_role_definition_id != null ? var.cluster_reader_role_definition_id : one(azurerm_role_definition.cluster_reader[*].role_definition_id)
}

resource "azurerm_role_definition" "cluster_reader" {
  count             = var.guard_enabled && var.cluster_reader_role_definition_id == null ? 1 : 0
  name              = "Zoorik Cluster Reader v1"
  scope             = local.subscription_scope
  description       = "Lets the zoorik-agent of one AKS cluster read that cluster. It changes nothing."
  assignable_scopes = local.assignable_scopes

  permissions {
    actions = ["Microsoft.ContainerService/managedClusters/read"]
  }
}

resource "azurerm_role_assignment" "cluster_reader" {
  count                            = var.guard_enabled ? 1 : 0
  scope                            = local.cluster_id
  role_definition_id               = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/${local.cluster_reader_role_definition_id}"
  principal_id                     = azurerm_user_assigned_identity.agent.principal_id
  principal_type                   = "ServicePrincipal"
  description                      = local.guard_description
  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "guard_pull" {
  for_each                         = local.pull_registries
  scope                            = each.value
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_user_assigned_identity.agent.principal_id
  principal_type                   = "ServicePrincipal"
  description                      = local.guard_description
  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "guard_push" {
  count                            = var.guard_enabled && local.guard_host != null ? 1 : 0
  scope                            = var.app_registries[local.guard_host]
  role_definition_name             = "AcrPush"
  principal_id                     = azurerm_user_assigned_identity.agent.principal_id
  principal_type                   = "ServicePrincipal"
  description                      = local.guard_description
  skip_service_principal_aad_check = true
}
