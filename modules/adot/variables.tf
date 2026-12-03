variable "cluster_name" {
  description = "K8s cluster name."
  type        = string
}

variable "cluster_version" {
  type        = string
  default     = "1.35"
  description = "Version of eks cluster"
}

variable "most_recent" {
  type        = bool
  default     = true
  description = "Whether to use addon latest compatible version"
}

variable "eks_oidc_root_ca_thumbprint" {
  description = "EKS oidc root ca thumbprint."
  type        = string
}

variable "oidc_provider_arn" {
  description = "EKC oidc provider arn."
  type        = string
}

variable "adot_version" {
  description = "The version of the AWS Distro for OpenTelemetry addon to use. If not passed it will get compatible version based on cluster_version and most_recent"
  type        = string
  default     = null
}

variable "namespace" {
  description = "The namespace to install the AWS Distro for OpenTelemetry addon."
  type        = string
  default     = "meta-system"
}

variable "create_namespace" {
  type        = bool
  default     = false
  description = "Create namespace if requested"
}

variable "chart_version" {
  type        = string
  default     = "0.15.6"
  description = "The app chart version"
}

variable "adot_collector_policy_arns" {
  description = "List of IAM policy ARNs to attach to the ADOT collector service account."
  type        = list(string)
  default     = []
}

variable "adot_config" {
  description = "accept_namespace_regex defines the list of namespaces from which metrics will be exported, and additional_metrics defines additional metrics to export."
  type = object({
    accept_namespace_regex = optional(string, "(default|kube-system)") # Namespaces from which metrics are exported.
    additional_metrics     = optional(list(string), [])                # Additional node-level metrics to export.
    log_group_name         = optional(string, "adot")                  # CloudWatch log group for collector output.
    log_retention          = optional(number, 14)                      # CloudWatch log retention in days.
    helm_values            = optional(any, null)                       # Full custom collector values; priority is appended separately.
    priority_class_name    = optional(string, null)                    # Existing PriorityClass for collector pods; null keeps the chart default.
    logging_enable         = optional(bool, false)                     # Enable collector logging.
    memory_limiter = optional(object(                                  # Collector memory limiter settings.
      {
        limit_mib      = optional(number, 1000) # Memory limiter maximum in MiB.
        check_interval = optional(string, "1s") # Memory limiter sampling interval.
      }
      ), {
      limit_mib      = 1000 # Memory limiter maximum in MiB.
      check_interval = "1s" # Memory limiter sampling interval.
      }
    )
    resources = optional(object({          # Collector resource requests and limits.
      limit = object({                     # Collector container resource limits.
        cpu    = optional(string, "200m")  # CPU allocation or scheduling request.
        memory = optional(string, "200Mi") # Memory allocation or scheduling request.
      })
      requests = object({                  # Collector pod scheduling resource requests.
        cpu    = optional(string, "200m")  # CPU allocation or scheduling request.
        memory = optional(string, "200Mi") # Memory allocation or scheduling request.
      })
      }), {
      limit = {          # Collector container resource limits.
        cpu    = "200m"  # CPU allocation or scheduling request.
        memory = "200Mi" # Memory allocation or scheduling request.
      }
      requests = {       # Collector pod scheduling resource requests.
        cpu    = "200m"  # CPU allocation or scheduling request.
        memory = "200Mi" # Memory allocation or scheduling request.
    } })
  })
  default = {
    accept_namespace_regex = "(default|kube-system)"
    additional_metrics     = []
    log_group_name         = "adot"
    log_retention          = 14
    logging_enable         = false
    # ADOT helm chart values.yaml, if you don't use variable adot will be deployed with module default values file
    helm_values = null
    resources = {
      limit = {
        cpu    = "200m"
        memory = "200Mi"
      }
      requests = {
        cpu    = "200m"
        memory = "200Mi"
      }
    }
  }
}

variable "region" {
  description = "AWS Region"
  type        = string
}

variable "prometheus_metrics" {
  description = "Prometheus Metrics"
  type        = any
  default     = []
}

variable "adot_log_group_name" {
  description = "ADOT log group name"
  type        = string
  default     = "adot_log_group_name"
}
