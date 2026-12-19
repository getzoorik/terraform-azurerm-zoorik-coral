variable "subscription_id" {
  description = "Subscription of the AKS cluster."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group of the AKS cluster."
  type        = string
}

variable "cluster_name" {
  description = "Name of the AKS cluster."
  type        = string
}

variable "connect_token" {
  description = "The connect token from the Connect dialog in the Zoorik console."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "guard_registry" {
  description = "The registry Guard pushes patched images to, <name>.azurecr.io[/path]."
  type        = string
  default     = null
}

variable "app_registries" {
  description = "The Azure container registries the apps pull from, each login server to its resource id."
  type        = map(string)
  default     = {}
}
