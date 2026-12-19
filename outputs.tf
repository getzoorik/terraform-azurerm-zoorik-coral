output "client_id" {
  description = "Client id of the agent's managed identity: the identity to pick in the AKS app's form, or the chart value serviceAccount.azureClientId."
  value       = azurerm_user_assigned_identity.agent.client_id
}

output "role_definition_id" {
  description = "GUID of the \"Zoorik Node Manager v1\" role, to pass as role_definition_id for the tenant's other clusters."
  value       = local.role_definition_id
}

output "offer_reader_role_definition_id" {
  description = "GUID of the \"Zoorik Machine Offer Reader v2\" role, to pass as offer_reader_role_definition_id for the tenant's other clusters."
  value       = local.offer_reader_role_definition_id
}

output "cluster_reader_role_definition_id" {
  description = "GUID of the \"Zoorik Cluster Reader v1\" role, to pass as cluster_reader_role_definition_id for the tenant's other clusters. Null with Guard off and no role given."
  value       = local.cluster_reader_role_definition_id
}
