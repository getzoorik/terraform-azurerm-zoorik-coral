mock_provider "azurerm" {
  override_data {
    target = data.azurerm_kubernetes_cluster.this
    values = {
      location            = "centralindia"
      oidc_issuer_enabled = true
      oidc_issuer_url     = "https://centralindia.oic.prod-aks.azure.com/00000000-0000-0000-0000-00000000000a/00000000-0000-0000-0000-00000000000b/"
    }
  }

  override_resource {
    target = azurerm_user_assigned_identity.agent
    values = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/zoorik-agent-shop"
      client_id    = "11111111-1111-1111-1111-111111111111"
      principal_id = "22222222-2222-2222-2222-222222222222"
    }
  }
}

mock_provider "helm" {}

variables {
  cluster_id    = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop"
  connect_token = "zoorik_v1_AAAAAAAAAAAAAAAAAAAAAA_BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"
}

run "install" {
  command = apply

  assert {
    condition     = helm_release.agent[0].set_wo_revision == 1 && helm_release.agent[0].set_wo == null
    error_message = "The install sends the token write-only, at revision 1, and keeps none of it."
  }
}

run "a_later_change_raises_the_revision_to_send_the_token_again" {
  command = plan

  variables {
    chart_version          = "20270101.000000.0"
    connect_token_revision = 2
  }

  assert {
    condition     = helm_release.agent[0].version == "20270101.000000.0" && helm_release.agent[0].set_wo_revision == 2
    error_message = "The upgrade carries a revision above the installed 1, so the provider sends the token again."
  }

  assert {
    condition     = helm_release.agent[0].set_wo == null
    error_message = "The token sent again stays out of the plan."
  }
}
