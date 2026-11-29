<p align="center">
  <img alt="Zoorik. Reduce cloud cost, autonomously." src=".github/brand/zoorik-reveal-tagline-banner-on-navy-960x240.gif" width="100%">
</p>

# terraform-azurerm-zoorik-coral

The Azure permissions the Coral agent needs on one AKS cluster. It creates the same identity, credential, role and assignment that `zoorikctl connect` creates, with the same names and tag, so zoorikctl sees them as already done.

With this module and the coral-agent chart, Coral sizes pods and runs no machines. It runs the machines only after `zoorikctl connect`, which needs your Azure sign-in once.

## What it creates

- The user-assigned managed identity `zoorik-agent-<cluster>`, in the cluster's resource group and location, tagged `zoorik-cluster=<cluster id>`.
- The federated credential `zoorik-agent` on that identity. It uses the cluster's OIDC issuer, the subject `system:serviceaccount:zoorik-agent:zoorik-agent` and the audience `api://AzureADTokenExchange`.
- The custom role `Zoorik Node Manager v1`, defined at the subscription. It can read the cluster, its agent pools and their machines, delete named machines, and read its own permissions.
- One assignment of that role to the identity, scoped to this cluster only.

## Before you apply

- Turn on the cluster's OIDC issuer and workload identity (`oidc_issuer_enabled` and `workload_identity_enabled`).
- Point the azurerm provider at the cluster's subscription.
- Custom role names are unique across a tenant, so only one module call creates the role. Every other cluster passes that call's `role_definition_id` output. If those clusters are in other subscriptions, list those subscriptions in the creating call's `role_assignable_scopes`.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `cluster_id` | string | | The AKS cluster's resource id. |
| `location` | string | | The AKS cluster's location. |
| `oidc_issuer_url` | string | | The AKS cluster's OIDC issuer URL. |
| `role_definition_id` | string | `null` | The GUID of an existing `Zoorik Node Manager v1` role to use instead of creating one. |
| `role_assignable_scopes` | list(string) | `[]` | Where the created role may be assigned. Empty means this subscription only. |

## Outputs

| Name | Description |
|---|---|
| `client_id` | The client id of the agent's identity. |
| `role_definition_id` | The GUID of the role, for the tenant's other clusters. |

## Helm values for the coral-agent chart

```yaml
clusterResourceId: <cluster_id>
serviceAccount:
  annotations:
    azure.workload.identity/client-id: <client_id>
```

The namespace and the service account are both fixed at `zoorik-agent`, because the federated credential is bound to them.

## Your own node pool code

After `zoorikctl connect`, your cluster and its pools change in four ways:

- Connect switches the cluster autoscaler off on each autoscaled pool.
- Connect moves each system pool to a cheaper machine size when Azure sells one that fits.
- Connect turns node auto provisioning on, without its built-in pools.
- Coral then empties the pools onto its NodePool `zoorik`, one machine at a time, and each machine it removes lowers its pool's count. The system pool keeps one machine.

If Terraform manages them, ignore these changes, or each apply tries to undo them:

```hcl
lifecycle {
  ignore_changes = [
    node_count,
    auto_scaling_enabled,
    min_count,
    max_count,
    vm_size,
  ]
}
```

That block is for `azurerm_kubernetes_cluster_node_pool`. On `azurerm_kubernetes_cluster`, the same fields sit under `default_node_pool[0]`, and you also ignore `node_provisioning_profile`.

---

<p align="center"><sub><a href="https://zoorik.com">zoorik.com</a> · <a href="https://zoorik.com/docs">Docs</a> · <a href="https://zoorik.com/security">Security</a> · <a href="https://github.com/getzoorik">Zoorik on GitHub</a></sub></p>
<p align="center"><sub>The Zoorik, Coral and Amoeba names and logos belong to Zoorik Private Limited.</sub></p>
