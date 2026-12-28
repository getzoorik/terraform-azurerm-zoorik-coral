variable "cluster_id" {
  description = "Resource id of the AKS cluster, /subscriptions/<subscription>/resourceGroups/<group>/providers/Microsoft.ContainerService/managedClusters/<name>."
  type        = string

  validation {
    condition     = can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.ContainerService/managedClusters/[^/]+$", var.cluster_id))
    error_message = "cluster_id is not an AKS cluster's resource id: give /subscriptions/<subscription>/resourceGroups/<group>/providers/Microsoft.ContainerService/managedClusters/<name>."
  }
}

variable "connect_token" {
  description = "The connect token from the Connect dialog in the Zoorik console. It works once, within an hour of being issued. It reaches the chart write-only, so it is kept in neither the plan nor the state."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true

  validation {
    condition     = var.connect_token == null || can(regex("^zoorik_v1_[0-9A-Za-z]{22}_[0-9A-Za-z_-]{43}$", var.connect_token))
    error_message = "connect_token is not a Zoorik connect token: copy it from the Connect dialog in the Zoorik console."
  }
}

variable "connect_token_revision" {
  description = "Raise it by one with each new connect_token, so the chart receives it."
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.connect_token_revision >= 1 && floor(var.connect_token_revision) == var.connect_token_revision
    error_message = "connect_token_revision is a whole number, 1 or more."
  }
}

variable "node_optimization" {
  description = "Installs live migration, which Node optimization uses to move a pod to another machine without a restart: the privileged DaemonSet zoorik-lm-daemon on each Linux node. Set false when Node optimization is off in the Connect dialog. The chart then leaves live migration out, and an upgrade removes it."
  type        = bool
  default     = true
  nullable    = false
}

variable "guard_enabled" {
  description = "Installs Guard, which scans every running image for known vulnerabilities and patches their OS packages, and gives the agent's identity its registry rights."
  type        = bool
  default     = true
  nullable    = false
}

variable "patch_enabled" {
  description = "With Guard, installs Patch, which rebuilds an image with fixed OS packages: its BuildKit runs privileged in namespace zoorik-guard. Set false to scan only. The chart then keeps zoorik-guard at the restricted Pod Security level."
  type        = bool
  default     = true
  nullable    = false
}

variable "threats_enabled" {
  description = "Runs Threats with Guard: a sensor on each Linux node, in namespace zoorik-threat-sensor, that shows an attack while it happens. Off by default, as in the chart."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.threats_enabled || var.guard_enabled
    error_message = "threats_enabled is true and Guard is off: Threats runs with Guard, so set guard_enabled = true or leave threats_enabled out."
  }
}

variable "guard_registry" {
  description = "The registry Guard pushes patched images to, <name>.azurecr.io[/path], as you pick it in Coral's console. One of app_registries. The agent's identity gets AcrPush on it."
  type        = string
  default     = null

  validation {
    condition     = var.guard_registry == null || var.guard_enabled
    error_message = "guard_registry is set and Guard is off: Guard pushes patched images only with guard_enabled = true, so turn Guard on or leave guard_registry out."
  }

  validation {
    condition     = var.guard_registry == null || var.patch_enabled
    error_message = "guard_registry is set and Patch is off: only Patch pushes patched images, so set patch_enabled = true or leave guard_registry out."
  }

  validation {
    condition     = var.guard_registry == null || can(regex("^[a-z0-9][a-z0-9-]*\\.azurecr\\.io$", split("/", trim(lower(trimspace(var.guard_registry)), "/"))[0]))
    error_message = "The Guard registry ${coalesce(var.guard_registry, "-")} is not an Azure container registry, and this is an AKS cluster: give <name>.azurecr.io[/path], an Azure container registry the cluster pulls from."
  }

  validation {
    condition     = var.guard_registry == null || !can(regex("^[a-z0-9][a-z0-9-]*\\.azurecr\\.io$", split("/", trim(lower(trimspace(var.guard_registry)), "/"))[0])) || contains(keys(var.app_registries), split("/", trim(lower(trimspace(var.guard_registry)), "/"))[0])
    error_message = "The Guard registry ${coalesce(var.guard_registry, "-")} is not one of app_registries: Guard pushes only to a registry the cluster pulls from, so add it there."
  }
}

variable "app_registries" {
  description = "The Azure container registries the cluster's apps pull from, each login server to its resource id. With Guard on, the agent's identity gets AcrPull on each but the Guard registry."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([for host, id in var.app_registries : can(regex("^[a-z0-9][a-z0-9-]*\\.azurecr\\.io$", host)) &&
    can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.ContainerRegistry/registries/[^/]+$", id))])
    error_message = "app_registries maps each registry's login server, <name>.azurecr.io, to its resource id, /subscriptions/<subscription>/resourceGroups/<group>/providers/Microsoft.ContainerRegistry/registries/<name>."
  }
}

variable "chart_install" {
  description = "Installs the coral-agent chart. Set false when a marketplace installs it: the AKS app."
  type        = bool
  default     = true
  nullable    = false
}

variable "chart_version" {
  description = "Version of the coral-agent chart."
  type        = string
  default     = "20261228.155415.0"
  nullable    = false
}

variable "control_plane_url" {
  description = "Origin of the Zoorik control plane the console names, with no path and no trailing slash."
  type        = string
  default     = "https://app.zoorik.com"
  nullable    = false

  validation {
    condition     = can(regex("^https?://[^/]+$", var.control_plane_url))
    error_message = "control_plane_url is the control plane's origin only, such as https://app.zoorik.com: no path and no trailing slash."
  }
}

variable "role_definition_id" {
  description = "GUID of a \"Zoorik Node Manager v1\" role already defined in this tenant, for example the role_definition_id output of this module for another cluster. Role names are unique in a tenant, so only one cluster's module creates the role."
  type        = string
  default     = null
}

variable "offer_reader_role_definition_id" {
  description = "GUID of a \"Zoorik Machine Offer Reader v2\" role already defined in this tenant, for example the offer_reader_role_definition_id output of this module for another cluster."
  type        = string
  default     = null
}

variable "cluster_reader_role_definition_id" {
  description = "GUID of a \"Zoorik Cluster Reader v1\" role already defined in this tenant, for example the cluster_reader_role_definition_id output of this module for another cluster."
  type        = string
  default     = null
}

variable "role_assignable_scopes" {
  description = "Scopes the created roles may be assigned in, such as /subscriptions/<id> for every subscription in this tenant whose clusters will use them. Empty means this cluster's subscription only."
  type        = list(string)
  default     = []
  nullable    = false
}
