resource "helm_release" "agent" {
  count     = var.chart_install ? 1 : 0
  name      = "coral-agent"
  namespace = "default"
  chart     = "oci://ghcr.io/getzoorik/charts/coral-agent"
  version   = var.chart_version
  wait      = true
  timeout   = 600

  values = [yamlencode(merge({
    controlPlaneUrl   = var.control_plane_url
    clusterName       = local.cluster_name
    clusterResourceId = local.cluster_id
    installedBy       = "terraform"
    serviceAccount    = { azureClientId = azurerm_user_assigned_identity.agent.client_id }
    guard             = { enabled = var.guard_enabled, patch = var.patch_enabled, threats = var.threats_enabled }
  }, var.node_optimization ? {} : { nodeOptimization = false }))]

  set_wo          = [{ name = "connectToken.value", value = var.connect_token }]
  set_wo_revision = var.connect_token_revision

  lifecycle {
    precondition {
      condition     = var.connect_token != null
      error_message = "connect_token is needed to install the chart: copy one from the Connect dialog in the Zoorik console, or set chart_install = false."
    }
  }

  depends_on = [
    azurerm_federated_identity_credential.agent,
    azurerm_role_assignment.node_removal,
    azurerm_role_assignment.offer_reader,
    azurerm_role_assignment.cluster_reader,
    azurerm_role_assignment.guard_pull,
    azurerm_role_assignment.guard_push,
  ]
}
