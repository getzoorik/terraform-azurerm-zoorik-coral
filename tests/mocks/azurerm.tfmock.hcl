override_data {
  target = data.azurerm_kubernetes_cluster.this
  values = {
    location            = "centralindia"
    oidc_issuer_enabled = true
    oidc_issuer_url     = "https://centralindia.oic.prod-aks.azure.com/00000000-0000-0000-0000-00000000000a/00000000-0000-0000-0000-00000000000b/"
  }
}

override_resource {
  target          = azurerm_user_assigned_identity.agent
  override_during = plan
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/zoorik-agent-shop"
    client_id    = "11111111-1111-1111-1111-111111111111"
    principal_id = "22222222-2222-2222-2222-222222222222"
  }
}

override_resource {
  target          = azurerm_role_definition.node_removal
  override_during = plan
  values = {
    role_definition_id = "33333333-3333-3333-3333-333333333333"
  }
}

override_resource {
  target          = azurerm_role_definition.offer_reader
  override_during = plan
  values = {
    role_definition_id = "44444444-4444-4444-4444-444444444444"
  }
}

override_resource {
  target          = azurerm_role_definition.cluster_reader
  override_during = plan
  values = {
    role_definition_id = "77777777-7777-7777-7777-777777777777"
  }
}
