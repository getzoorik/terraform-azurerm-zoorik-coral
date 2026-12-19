locals {
  cluster_id_parts   = split("/", var.cluster_id)
  subscription_scope = "/subscriptions/${local.cluster_id_parts[2]}"
  resource_group     = local.cluster_id_parts[4]
  cluster_name       = local.cluster_id_parts[8]
  cluster_id         = "${local.subscription_scope}/resourceGroups/${local.resource_group}/providers/Microsoft.ContainerService/managedClusters/${local.cluster_name}"
  cluster_tag        = length(local.cluster_id) <= 256 ? local.cluster_id : "sha256:${sha256(lower(local.cluster_id))}"
  assignable_scopes  = coalescelist(var.role_assignable_scopes, [local.subscription_scope])

  agent_subject = "system:serviceaccount:zoorik-agent:zoorik-agent"

  role_definition_id              = var.role_definition_id != null ? var.role_definition_id : one(azurerm_role_definition.node_removal[*].role_definition_id)
  offer_reader_role_definition_id = var.offer_reader_role_definition_id != null ? var.offer_reader_role_definition_id : one(azurerm_role_definition.offer_reader[*].role_definition_id)
}

data "azurerm_kubernetes_cluster" "this" {
  name                = local.cluster_name
  resource_group_name = local.resource_group

  lifecycle {
    postcondition {
      condition     = self.oidc_issuer_enabled == true
      error_message = "The AKS cluster ${local.cluster_name} has its OIDC issuer off, so the agent cannot sign in to Azure as its identity. Turn on the cluster's OIDC issuer and workload identity, and plan again."
    }
  }
}

resource "azurerm_user_assigned_identity" "agent" {
  name                = "zoorik-agent-${local.cluster_name}"
  resource_group_name = local.resource_group
  location            = data.azurerm_kubernetes_cluster.this.location
  tags = {
    zoorik-cluster    = local.cluster_tag
    zoorik-created-by = "terraform"
  }
}

resource "azurerm_federated_identity_credential" "agent" {
  name                      = "zoorik-agent"
  user_assigned_identity_id = azurerm_user_assigned_identity.agent.id
  issuer                    = data.azurerm_kubernetes_cluster.this.oidc_issuer_url
  subject                   = local.agent_subject
  audience                  = ["api://AzureADTokenExchange"]
}

resource "azurerm_role_definition" "node_removal" {
  count             = var.role_definition_id == null ? 1 : 0
  name              = "Zoorik Node Manager v1"
  scope             = local.subscription_scope
  description       = "Lets the zoorik-agent of one AKS cluster read its agent pools and delete specific machines it has already drained. It cannot create, change or resize a pool."
  assignable_scopes = local.assignable_scopes

  permissions {
    actions = [
      "Microsoft.ContainerService/managedClusters/read",
      "Microsoft.ContainerService/managedClusters/agentPools/read",
      "Microsoft.ContainerService/managedClusters/agentPools/machines/read",
      "Microsoft.ContainerService/managedClusters/agentPools/deleteMachines/action",
      "Microsoft.Authorization/permissions/read",
    ]
  }
}

resource "azurerm_role_assignment" "node_removal" {
  scope                            = local.cluster_id
  role_definition_id               = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/${local.role_definition_id}"
  principal_id                     = azurerm_user_assigned_identity.agent.principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

resource "azurerm_role_definition" "offer_reader" {
  count             = var.offer_reader_role_definition_id == null ? 1 : 0
  name              = "Zoorik Machine Offer Reader v2"
  scope             = local.subscription_scope
  description       = "Lets the zoorik-agent of AKS clusters read the machine sizes a subscription can buy in a region, the compute quotas and their use and spot placement scores, and ask Azure Policy whether a size is allowed. It changes nothing."
  assignable_scopes = local.assignable_scopes

  permissions {
    actions = [
      "Microsoft.Compute/skus/read",
      "Microsoft.Compute/locations/usages/read",
      "Microsoft.Compute/locations/placementScores/generate/action",
      "Microsoft.PolicyInsights/checkPolicyRestrictions/read",
    ]
  }
}

resource "azurerm_role_assignment" "offer_reader" {
  scope                            = local.subscription_scope
  role_definition_id               = "${local.subscription_scope}/providers/Microsoft.Authorization/roleDefinitions/${local.offer_reader_role_definition_id}"
  principal_id                     = azurerm_user_assigned_identity.agent.principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}
