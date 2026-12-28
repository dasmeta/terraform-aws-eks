variable "name" {
  type        = string
  default     = "metrics-server"
  description = "Metrics server name."
}

variable "chart_version" {
  type        = string
  default     = "7.4.12"
  description = "The app chart version"
}

variable "configs" {
  type = object({
    replicas              = optional(number) # Full replicas; omitted keeps the chart default.
    resources             = optional(any)    # Per-replica Kubernetes resource requests and limits.
    affinity              = optional(any)    # Kubernetes affinity, including host separation.
    pod_disruption_budget = optional(any)    # Chart disruption-budget configuration.
  })
  default     = {}
  nullable    = false
  description = "Optional HA settings; omitted fields preserve the owned chart defaults."

  validation {
    condition     = var.configs.replicas == null ? true : (var.configs.replicas >= 1 && floor(var.configs.replicas) == var.configs.replicas)
    error_message = "replicas must be a positive whole number when provided."
  }
}

variable "extra_configs" {
  type        = any
  default     = {}
  nullable    = false
  description = "Additional chart values, applied after configs."
}
