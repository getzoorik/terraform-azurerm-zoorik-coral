<p align="center">
  <img alt="Zoorik. Unified Kubernetes Infrastructure Optimization." src=".github/brand/zoorik-banner-2560x640.jpg" width="100%">
</p>

# terraform-azurerm-zoorik-coral

Installs Coral, with Guard, on one AKS cluster in one `terraform apply`. The module makes the agent's Azure identity and gives it every right `zoorikctl cluster connect` gives it, with the same names, then installs the coral-agent chart.

```hcl
module "zoorik_coral" {
  source  = "getzoorik/zoorik-coral/azurerm"
  version = "~> 0.3"

  cluster_id     = azurerm_kubernetes_cluster.shop.id
  connect_token  = var.connect_token
  guard_registry = "shopacr.azurecr.io"
  app_registries = {
    "shopacr.azurecr.io" = azurerm_container_registry.shop.id
    "baseacr.azurecr.io" = data.azurerm_container_registry.base.id
  }
}
```

That call plans the identity, the node-removal roles, read on its own cluster, AcrPull on baseacr, AcrPush on shopacr, and the chart. Pick shopacr in Coral's console after the apply, and Patch turns on once the agent may push there. `examples/basic` also configures the two providers.

## What it makes

1. The user-assigned managed identity `zoorik-agent-<cluster>`, in the cluster's resource group and location, tagged `zoorik-cluster=<cluster id>` and `zoorik-created-by=terraform`.
2. The federated credential `zoorik-agent` on that identity. It trusts only the subject `system:serviceaccount:zoorik-agent:zoorik-agent`, through the cluster's OIDC issuer, for the audience `api://AzureADTokenExchange`.
3. The custom role `Zoorik Node Manager v1`, defined at the subscription and assigned on this cluster only. It reads the cluster, its agent pools and their machines, deletes named machines, and reads its own permissions.
4. The custom role `Zoorik Machine Offer Reader v2`, defined and assigned at the subscription. It reads the machine sizes on offer, the compute quotas and their use and spot placement scores, and asks Azure Policy whether a size is allowed. It changes nothing.
5. With Guard on:
   - the custom role `Zoorik Cluster Reader v1`, defined at the subscription with the single action `Microsoft.ContainerService/managedClusters/read`, and assigned on this cluster only;
   - `AcrPull` on each of `app_registries` but the Guard registry, and `AcrPush` on the Guard registry, each scoped to the registry. The push right spans the registry; Guard writes only under `guard/`, and never deletes an image.

   Each of Guard's assignments is described `Zoorik Guard for <cluster id>`.
6. Last, unless `chart_install = false`: the coral-agent chart from `oci://ghcr.io/getzoorik/charts/coral-agent`, release `coral-agent` in namespace `default`, at `chart_version`. It sets `controlPlaneUrl`, `clusterName`, `clusterResourceId`, `installedBy=terraform`, `guard.enabled`, `guard.patch`, `guard.threats`, `nodeOptimization=false` while `node_optimization` is false, and `serviceAccount.azureClientId`, and passes the token write-only. The apply waits up to 10 minutes for the agent, at least 2, and fails with Helm's error if the agent is not ready.

Every assignment is to the identity as a service principal.

## Before you apply

- Terraform 1.11 or later.
- The cluster's OIDC issuer and workload identity on (`oidc_issuer_enabled` and `workload_identity_enabled`).
- The azurerm provider pointed at the cluster's subscription, and the helm provider pointed at the cluster, as in `examples/basic`. The module configures neither.
- Custom role names are unique in a tenant, so only one module call creates the roles. Every other cluster passes that call's `role_definition_id`, `offer_reader_role_definition_id` and `cluster_reader_role_definition_id` outputs. If those clusters are in other subscriptions, list the subscriptions in the creating call's `role_assignable_scopes`.

## What stops the plan

Before any change, the plan stops with the reason when:

- the Guard registry is set with Guard off;
- the Guard registry is set with Patch off;
- the Guard registry is not an Azure container registry;
- the Guard registry is not one of `app_registries`;
- the cluster's OIDC issuer is off;
- `cluster_id`, `app_registries`, `connect_token` or `control_plane_url` is not in its form;
- the chart is to be installed with no token.

The azurerm provider does not report whether workload identity is on, so the plan cannot check it. Without it the agent cannot sign in to Azure.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `cluster_id` | string | | The AKS cluster's resource id. |
| `connect_token` | string | `null` | The connect token from the Connect dialog. Sensitive and ephemeral. Needed when `chart_install` is true. |
| `connect_token_revision` | number | `1` | Raise it by one with each new `connect_token`. |
| `node_optimization` | bool | `true` | Installs live migration, which Node optimization uses to move a pod without a restart: the privileged DaemonSet `zoorik-lm-daemon` on each Linux node. `false` when Node optimization is off in the Connect dialog. |
| `guard_enabled` | bool | `true` | Installs Guard and gives the identity its registry rights. |
| `guard_registry` | string | `null` | The registry Guard pushes patched images to, `<name>.azurecr.io[/path]`. One of `app_registries`. |
| `patch_enabled` | bool | `true` | With Guard, installs Patch, whose BuildKit runs privileged in `zoorik-guard`. `false` scans only, and needs `guard_registry` left out. |
| `threats_enabled` | bool | `false` | Runs Threats with Guard: a sensor on each Linux node that shows an attack while it happens. |
| `app_registries` | map(string) | `{}` | The registries the apps pull from, each login server to its resource id. |
| `chart_install` | bool | `true` | Installs the chart. `false` when the AKS app installs it. |
| `chart_version` | string | the Zoorik release's chart | The coral-agent chart version. See [The chart version](#the-chart-version). |
| `control_plane_url` | string | `https://app.zoorik.com` | The control plane origin the console names. |
| `role_definition_id` | string | `null` | The GUID of an existing `Zoorik Node Manager v1` role to assign instead of defining one. |
| `offer_reader_role_definition_id` | string | `null` | The GUID of an existing `Zoorik Machine Offer Reader v2` role to assign instead of defining one. |
| `cluster_reader_role_definition_id` | string | `null` | The GUID of an existing `Zoorik Cluster Reader v1` role to assign instead of defining one. |
| `role_assignable_scopes` | list(string) | `[]` | Where the defined roles may be assigned. Empty means this subscription only. |

## Outputs

| Name | Description |
|---|---|
| `client_id` | The client id of the agent's identity. |
| `role_definition_id` | The GUID of `Zoorik Node Manager v1`, for the tenant's other clusters. |
| `offer_reader_role_definition_id` | The GUID of `Zoorik Machine Offer Reader v2`, for the tenant's other clusters. |
| `cluster_reader_role_definition_id` | The GUID of `Zoorik Cluster Reader v1`, for the tenant's other clusters. Null with Guard off. |

## The chart version

Each Zoorik release publishes a new patch version of this module whose `chart_version` default is that release's coral-agent chart, the one Zoorik runs in production. Taking a new module version upgrades the chart, so raise `connect_token_revision` with it. The values the module sets, `installedBy`, `guard.enabled`, `guard.patch`, `guard.threats` and `serviceAccount.azureClientId`, need chart `20261224.162850.0` or later. `node_optimization = false` sets `nodeOptimization`, which needs a chart newer than `20261228.155415.0`: an older chart refuses the value.

## The connect token

A token works once, within an hour of being issued. The module hands it to the chart through Helm's write-only `set_wo`, so neither the plan nor the state holds it. Declare the variable you pass it from as `ephemeral = true`, as `examples/basic` does.

The release gets the token only when `connect_token_revision` rises, and the chart needs it on every change. So any later change to the release, such as a new `chart_version`, needs `connect_token_revision` raised by one with a token passed: the same token works, as the agent keeps its own credential after the first connect, and a new one connects the cluster again.

## With the AKS app

The module reads the cluster, so the cluster exists first; the AKS app then adds only its extension to it, and the extension installs the chart. Set `chart_install = false`, apply, and pick the identity with the `client_id` output in the app's form. `connect_token` is then not needed.

## Running the machines

Coral sizes pods from the first apply. To run the machines too, run `zoorikctl cluster connect` once, which needs your Azure sign-in. Connect checks the cluster, then:

- switches the cluster autoscaler off on each autoscaled pool;
- turns node auto provisioning on, without its built-in pools.

Coral then empties the pools onto its NodePool `zoorik`, one machine at a time, and each machine it removes lowers its pool's count. The system pool keeps one machine.

If Terraform manages the cluster, ignore those changes, or each apply undoes them. One line on the cluster for the built-in pools, and one on each pool for its size and autoscaler settings:

```hcl
resource "azurerm_kubernetes_cluster" "shop" {
  # ...

  lifecycle {
    ignore_changes = [
      node_provisioning_profile,
      default_node_pool[0].node_count, default_node_pool[0].auto_scaling_enabled, default_node_pool[0].min_count, default_node_pool[0].max_count,
    ]
  }
}

resource "azurerm_kubernetes_cluster_node_pool" "apps" {
  # ...

  lifecycle {
    ignore_changes = [node_count, auto_scaling_enabled, min_count, max_count]
  }
}
```

## Removing Coral

Run `zoorikctl cluster disconnect --kube-context <context>`, then `terraform destroy`, which needs no `connect_token`. Disconnect tells Zoorik, moves your apps off the machines Coral added, hands back what Coral changed, and uninstalls the chart last. Never destroy first: it deletes the agent's key, so Zoorik is never told and Coral's changes and machines stay behind. Patched images stay in your registry.

---

<p align="center"><sub><a href="https://zoorik.com">zoorik.com</a> · <a href="https://zoorik.com/docs">Docs</a> · <a href="https://zoorik.com/security">Security</a> · <a href="https://github.com/getzoorik">Zoorik on GitHub</a></sub></p>
<p align="center"><sub>The Zoorik name and logo belong to Zoorik Private Limited.</sub></p>
