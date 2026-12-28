mock_provider "azurerm" {
  source = "./tests/mocks"
}

mock_provider "helm" {}

variables {
  cluster_id     = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop"
  connect_token  = "zoorik_v1_AAAAAAAAAAAAAAAAAAAAAA_BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"
  guard_registry = "shopacr.azurecr.io/team"
  app_registries = {
    "shopacr.azurecr.io" = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/acr-rg/providers/Microsoft.ContainerRegistry/registries/shopacr"
    "baseacr.azurecr.io" = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/base-rg/providers/Microsoft.ContainerRegistry/registries/baseacr"
  }
}

run "identity_is_trusted_only_by_the_agent_and_tagged_terraform" {
  command = plan

  assert {
    condition     = azurerm_user_assigned_identity.agent.name == "zoorik-agent-shop" && azurerm_user_assigned_identity.agent.resource_group_name == "shop-rg" && azurerm_user_assigned_identity.agent.location == "centralindia"
    error_message = "The identity is zoorik-agent-<cluster> in the cluster's resource group and location."
  }

  assert {
    condition = azurerm_user_assigned_identity.agent.tags == tomap({
      zoorik-cluster    = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop"
      zoorik-created-by = "terraform"
    })
    error_message = "The identity is tagged zoorik-cluster=<cluster id> and zoorik-created-by=terraform."
  }

  assert {
    condition = (azurerm_federated_identity_credential.agent.name == "zoorik-agent" &&
      azurerm_federated_identity_credential.agent.subject == "system:serviceaccount:zoorik-agent:zoorik-agent" &&
      azurerm_federated_identity_credential.agent.audience == tolist(["api://AzureADTokenExchange"]) &&
    azurerm_federated_identity_credential.agent.issuer == "https://centralindia.oic.prod-aks.azure.com/00000000-0000-0000-0000-00000000000a/00000000-0000-0000-0000-00000000000b/")
    error_message = "The federated credential zoorik-agent trusts only zoorik-agent/zoorik-agent through the cluster's OIDC issuer."
  }

  assert {
    condition     = output.client_id == "11111111-1111-1111-1111-111111111111"
    error_message = "client_id is the identity's client id."
  }
}

run "node_removal_rights_are_written_as_connect_writes_them" {
  command = plan

  assert {
    condition = (azurerm_role_definition.node_removal[0].name == "Zoorik Node Manager v1" &&
      azurerm_role_definition.node_removal[0].scope == "/subscriptions/00000000-0000-0000-0000-000000000001" &&
      azurerm_role_definition.node_removal[0].description == "Lets the zoorik-agent of one AKS cluster read its agent pools and delete specific machines it has already drained. It cannot create, change or resize a pool." &&
    azurerm_role_definition.node_removal[0].assignable_scopes == tolist(["/subscriptions/00000000-0000-0000-0000-000000000001"]))
    error_message = "The Node Manager role carries connect's name, description and assignable scope."
  }

  assert {
    condition = azurerm_role_definition.node_removal[0].permissions[0].actions == tolist([
      "Microsoft.ContainerService/managedClusters/read",
      "Microsoft.ContainerService/managedClusters/agentPools/read",
      "Microsoft.ContainerService/managedClusters/agentPools/machines/read",
      "Microsoft.ContainerService/managedClusters/agentPools/deleteMachines/action",
      "Microsoft.Authorization/permissions/read",
    ])
    error_message = "The Node Manager role allows connect's five actions and nothing else."
  }

  assert {
    condition = (azurerm_role_assignment.node_removal.scope == var.cluster_id &&
      azurerm_role_assignment.node_removal.role_definition_id == "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Authorization/roleDefinitions/33333333-3333-3333-3333-333333333333" &&
      azurerm_role_assignment.node_removal.principal_id == "22222222-2222-2222-2222-222222222222" &&
      azurerm_role_assignment.node_removal.principal_type == "ServicePrincipal" &&
    azurerm_role_assignment.node_removal.description == null)
    error_message = "Node Manager is assigned to the identity on this cluster only, as a service principal, with no description."
  }

  assert {
    condition = (azurerm_role_definition.offer_reader[0].name == "Zoorik Machine Offer Reader v2" &&
      azurerm_role_definition.offer_reader[0].scope == "/subscriptions/00000000-0000-0000-0000-000000000001" &&
      azurerm_role_definition.offer_reader[0].description == "Lets the zoorik-agent of AKS clusters read the machine sizes a subscription can buy in a region, the compute quotas and their use and spot placement scores, and ask Azure Policy whether a size is allowed. It changes nothing." &&
    azurerm_role_definition.offer_reader[0].assignable_scopes == tolist(["/subscriptions/00000000-0000-0000-0000-000000000001"]))
    error_message = "The Machine Offer Reader role carries connect's name, description and assignable scope."
  }

  assert {
    condition = azurerm_role_definition.offer_reader[0].permissions[0].actions == tolist([
      "Microsoft.Compute/skus/read",
      "Microsoft.Compute/locations/usages/read",
      "Microsoft.Compute/locations/placementScores/generate/action",
      "Microsoft.PolicyInsights/checkPolicyRestrictions/read",
    ])
    error_message = "The Machine Offer Reader role allows connect's four reads and nothing else."
  }

  assert {
    condition = (azurerm_role_assignment.offer_reader.scope == "/subscriptions/00000000-0000-0000-0000-000000000001" &&
      azurerm_role_assignment.offer_reader.role_definition_id == "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Authorization/roleDefinitions/44444444-4444-4444-4444-444444444444" &&
    azurerm_role_assignment.offer_reader.principal_type == "ServicePrincipal")
    error_message = "Machine Offer Reader is assigned to the identity on the cluster's subscription, as a service principal."
  }
}

run "guard_reads_each_app_registry_and_pushes_to_the_guard_registry" {
  command = plan

  assert {
    condition     = toset(keys(azurerm_role_assignment.guard_pull)) == toset(["baseacr.azurecr.io"])
    error_message = "AcrPull goes on each app registry but the Guard registry."
  }

  assert {
    condition = (azurerm_role_assignment.guard_pull["baseacr.azurecr.io"].scope == "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/base-rg/providers/Microsoft.ContainerRegistry/registries/baseacr" &&
      azurerm_role_assignment.guard_pull["baseacr.azurecr.io"].role_definition_name == "AcrPull" &&
      azurerm_role_assignment.guard_pull["baseacr.azurecr.io"].principal_type == "ServicePrincipal" &&
    azurerm_role_assignment.guard_pull["baseacr.azurecr.io"].description == "Zoorik Guard for /subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop")
    error_message = "AcrPull is scoped to the registry, for a service principal, described Zoorik Guard for <cluster id>."
  }

  assert {
    condition = (length(azurerm_role_assignment.guard_push) == 1 &&
      azurerm_role_assignment.guard_push[0].scope == "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/acr-rg/providers/Microsoft.ContainerRegistry/registries/shopacr" &&
      azurerm_role_assignment.guard_push[0].role_definition_name == "AcrPush" &&
      azurerm_role_assignment.guard_push[0].principal_type == "ServicePrincipal" &&
    azurerm_role_assignment.guard_push[0].description == "Zoorik Guard for /subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop")
    error_message = "AcrPush is on the Guard registry's resource, whatever its path, described Zoorik Guard for <cluster id>."
  }
}

run "guard_reads_its_own_cluster_only" {
  command = plan

  assert {
    condition = (azurerm_role_definition.cluster_reader[0].name == "Zoorik Cluster Reader v1" &&
      azurerm_role_definition.cluster_reader[0].scope == "/subscriptions/00000000-0000-0000-0000-000000000001" &&
      azurerm_role_definition.cluster_reader[0].description == "Lets the zoorik-agent of one AKS cluster read that cluster. It changes nothing." &&
    azurerm_role_definition.cluster_reader[0].assignable_scopes == tolist(["/subscriptions/00000000-0000-0000-0000-000000000001"]))
    error_message = "The Cluster Reader role is defined at the subscription and assignable there."
  }

  assert {
    condition     = azurerm_role_definition.cluster_reader[0].permissions[0].actions == tolist(["Microsoft.ContainerService/managedClusters/read"])
    error_message = "The Cluster Reader role allows reading the managed cluster and nothing else."
  }

  assert {
    condition = (length(azurerm_role_assignment.cluster_reader) == 1 &&
      azurerm_role_assignment.cluster_reader[0].scope == var.cluster_id &&
      azurerm_role_assignment.cluster_reader[0].role_definition_id == "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Authorization/roleDefinitions/77777777-7777-7777-7777-777777777777" &&
      azurerm_role_assignment.cluster_reader[0].principal_id == "22222222-2222-2222-2222-222222222222" &&
      azurerm_role_assignment.cluster_reader[0].principal_type == "ServicePrincipal" &&
    azurerm_role_assignment.cluster_reader[0].description == "Zoorik Guard for /subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop")
    error_message = "Cluster Reader is assigned to the identity on this cluster only, as a service principal, described Zoorik Guard for <cluster id>."
  }

  assert {
    condition     = output.cluster_reader_role_definition_id == "77777777-7777-7777-7777-777777777777"
    error_message = "cluster_reader_role_definition_id is the role defined."
  }
}

run "chart_is_pinned_and_gets_guard_values_with_no_token_in_the_plan" {
  command = plan

  assert {
    condition = (helm_release.agent[0].chart == "oci://ghcr.io/getzoorik/charts/coral-agent" &&
      helm_release.agent[0].version == var.chart_version &&
      helm_release.agent[0].name == "coral-agent" &&
      helm_release.agent[0].namespace == "default" &&
      helm_release.agent[0].wait == true &&
    helm_release.agent[0].timeout == 600)
    error_message = "The chart is coral-agent from GHCR at the default chart_version, waited on for up to 600 seconds."
  }

  assert {
    condition = yamldecode(helm_release.agent[0].values[0]) == {
      controlPlaneUrl   = "https://app.zoorik.com"
      clusterName       = "shop"
      clusterResourceId = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop"
      installedBy       = "terraform"
      serviceAccount    = { azureClientId = "11111111-1111-1111-1111-111111111111" }
      guard             = { enabled = true, patch = true, threats = false }
    }
    error_message = "The chart gets the control plane, the cluster, installedBy=terraform, the identity's client id, Guard and Patch on, and no nodeOptimization, which the chart takes as on."
  }

  assert {
    condition     = helm_release.agent[0].set_wo == null && helm_release.agent[0].set_wo_revision == 1
    error_message = "The token reaches the chart only through the write-only set_wo, so the plan holds none of it."
  }

  assert {
    condition     = !strcontains(helm_release.agent[0].values[0], "zoorik_v1_")
    error_message = "The token is in no chart value Terraform keeps."
  }
}

run "guard_off_gives_no_registry_right" {
  command = plan

  variables {
    guard_enabled  = false
    guard_registry = null
  }

  assert {
    condition     = length(azurerm_role_assignment.guard_pull) == 0 && length(azurerm_role_assignment.guard_push) == 0
    error_message = "With Guard off the identity holds no registry right."
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).guard == { enabled = false, patch = true, threats = false }
    error_message = "With Guard off the chart gets guard.enabled=false."
  }

  assert {
    condition     = length(azurerm_role_definition.cluster_reader) == 0 && length(azurerm_role_assignment.cluster_reader) == 0 && output.cluster_reader_role_definition_id == null
    error_message = "With Guard off the identity cannot read the cluster through Guard's role."
  }

  assert {
    condition     = length(azurerm_role_definition.node_removal) == 1 && length(azurerm_role_definition.offer_reader) == 1
    error_message = "Node removal is the same with Guard off."
  }
}

run "patch_off_leaves_patch_out_of_the_chart" {
  command = plan

  variables {
    patch_enabled  = false
    guard_registry = null
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).guard == { enabled = true, patch = false, threats = false }
    error_message = "With Patch off the chart gets guard.patch=false."
  }

  assert {
    condition     = length(azurerm_role_assignment.guard_push) == 0
    error_message = "With Patch off the identity holds no push right."
  }
}

run "node_optimization_off_leaves_live_migration_out_of_the_chart" {
  command = plan

  variables {
    node_optimization = false
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).nodeOptimization == false
    error_message = "With Node optimization off the chart gets nodeOptimization=false, so it leaves live migration out."
  }
}

run "guard_without_a_registry_only_reads" {
  command = plan

  variables {
    guard_registry = null
  }

  assert {
    condition     = toset(keys(azurerm_role_assignment.guard_pull)) == toset(["baseacr.azurecr.io", "shopacr.azurecr.io"]) && length(azurerm_role_assignment.guard_push) == 0
    error_message = "With no Guard registry, AcrPull goes on every app registry and AcrPush nowhere."
  }
}

run "chart_install_off_makes_the_identity_for_the_aks_app" {
  command = plan

  variables {
    chart_install = false
    connect_token = null
  }

  assert {
    condition     = length(helm_release.agent) == 0
    error_message = "With chart_install off the module installs no chart."
  }

  assert {
    condition     = output.client_id == "11111111-1111-1111-1111-111111111111" && length(azurerm_role_assignment.guard_push) == 1 && length(azurerm_role_assignment.cluster_reader) == 1
    error_message = "With chart_install off the module still makes the identity and its rights, and outputs the client id."
  }
}

run "roles_of_another_cluster_are_assigned_not_defined" {
  command = plan

  variables {
    role_definition_id                = "55555555-5555-5555-5555-555555555555"
    offer_reader_role_definition_id   = "66666666-6666-6666-6666-666666666666"
    cluster_reader_role_definition_id = "88888888-8888-8888-8888-888888888888"
  }

  assert {
    condition     = length(azurerm_role_definition.node_removal) == 0 && length(azurerm_role_definition.offer_reader) == 0 && length(azurerm_role_definition.cluster_reader) == 0
    error_message = "Given role ids, the module defines no role."
  }

  assert {
    condition = (azurerm_role_assignment.node_removal.role_definition_id == "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Authorization/roleDefinitions/55555555-5555-5555-5555-555555555555" &&
      azurerm_role_assignment.offer_reader.role_definition_id == "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Authorization/roleDefinitions/66666666-6666-6666-6666-666666666666" &&
    azurerm_role_assignment.cluster_reader[0].role_definition_id == "/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Authorization/roleDefinitions/88888888-8888-8888-8888-888888888888")
    error_message = "Given role ids, the module assigns those roles."
  }

  assert {
    condition     = output.role_definition_id == "55555555-5555-5555-5555-555555555555" && output.offer_reader_role_definition_id == "66666666-6666-6666-6666-666666666666" && output.cluster_reader_role_definition_id == "88888888-8888-8888-8888-888888888888"
    error_message = "The outputs name the roles assigned."
  }
}

run "roles_are_assignable_where_asked" {
  command = plan

  variables {
    role_assignable_scopes = ["/subscriptions/00000000-0000-0000-0000-000000000001", "/subscriptions/00000000-0000-0000-0000-000000000002"]
  }

  assert {
    condition = (azurerm_role_definition.node_removal[0].assignable_scopes == tolist(["/subscriptions/00000000-0000-0000-0000-000000000001", "/subscriptions/00000000-0000-0000-0000-000000000002"]) &&
      azurerm_role_definition.offer_reader[0].assignable_scopes == tolist(["/subscriptions/00000000-0000-0000-0000-000000000001", "/subscriptions/00000000-0000-0000-0000-000000000002"]) &&
    azurerm_role_definition.cluster_reader[0].assignable_scopes == tolist(["/subscriptions/00000000-0000-0000-0000-000000000001", "/subscriptions/00000000-0000-0000-0000-000000000002"]))
    error_message = "Every role is assignable in every scope listed."
  }
}

run "connect_token_revision_is_the_write_only_revision" {
  command = plan

  variables {
    connect_token_revision = 2
  }

  assert {
    condition     = helm_release.agent[0].set_wo_revision == 2
    error_message = "connect_token_revision is the write-only value's revision."
  }
}

run "threats_on_reaches_the_chart_with_guard" {
  command = plan

  variables {
    threats_enabled = true
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).guard == { enabled = true, patch = true, threats = true }
    error_message = "With Threats on the chart gets guard.enabled=true and guard.threats=true."
  }
}
