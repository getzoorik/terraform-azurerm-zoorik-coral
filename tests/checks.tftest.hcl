mock_provider "azurerm" {
  source = "./tests/mocks"
}

mock_provider "helm" {}

variables {
  cluster_id     = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop"
  connect_token  = "zoorik_v1_AAAAAAAAAAAAAAAAAAAAAA_BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"
  guard_registry = "shopacr.azurecr.io"
  app_registries = {
    "shopacr.azurecr.io" = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/acr-rg/providers/Microsoft.ContainerRegistry/registries/shopacr"
  }
}

run "a_guard_registry_of_another_cloud_stops_the_plan" {
  command = plan

  variables {
    guard_registry = "123456789012.dkr.ecr.ap-south-1.amazonaws.com"
  }

  expect_failures = [var.guard_registry]
}

run "a_guard_registry_outside_the_app_registries_stops_the_plan" {
  command = plan

  variables {
    guard_registry = "otheracr.azurecr.io/team"
  }

  expect_failures = [var.guard_registry]
}

run "a_guard_registry_with_guard_off_stops_the_plan" {
  command = plan

  variables {
    guard_enabled = false
  }

  expect_failures = [var.guard_registry]
}

run "a_guard_registry_with_patch_off_stops_the_plan" {
  command = plan

  variables {
    patch_enabled = false
  }

  expect_failures = [var.guard_registry]
}

run "an_app_registry_without_its_resource_id_stops_the_plan" {
  command = plan

  variables {
    app_registries = { "shopacr.azurecr.io" = "shopacr" }
  }

  expect_failures = [var.app_registries]
}

run "a_cluster_with_its_oidc_issuer_off_stops_the_plan" {
  command = plan

  override_data {
    target = data.azurerm_kubernetes_cluster.this
    values = {
      location            = "centralindia"
      oidc_issuer_enabled = false
      oidc_issuer_url     = ""
    }
  }

  expect_failures = [data.azurerm_kubernetes_cluster.this]
}

run "a_cluster_id_that_is_not_an_aks_cluster_stops_the_plan" {
  command = plan

  variables {
    cluster_id = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/shop-rg/providers/Microsoft.Compute/virtualMachines/shop"
  }

  expect_failures = [var.cluster_id]
}

run "without_a_token_only_the_chart_install_stops_the_plan" {
  command = plan

  variables {
    connect_token = null
  }

  expect_failures = [helm_release.agent]
}

run "a_token_that_is_not_a_connect_token_stops_the_plan" {
  command = plan

  variables {
    connect_token = "not-a-token"
  }

  expect_failures = [var.connect_token]
}

run "a_token_revision_below_one_stops_the_plan" {
  command = plan

  variables {
    connect_token_revision = 0
  }

  expect_failures = [var.connect_token_revision]
}

run "a_control_plane_with_a_path_stops_the_plan" {
  command = plan

  variables {
    control_plane_url = "https://app.zoorik.com/coral"
  }

  expect_failures = [var.control_plane_url]
}

run "threats_with_guard_off_stops_the_plan" {
  command = plan

  variables {
    guard_enabled   = false
    guard_registry  = null
    threats_enabled = true
  }

  expect_failures = [var.threats_enabled]
}
