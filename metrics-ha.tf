locals {
  metrics_server_name              = var.metrics_server_name != null ? var.metrics_server_name : var.metrics_server.name
  metrics_server_chart_version     = var.metrics_server_chart_version != null ? var.metrics_server_chart_version : var.metrics_server.chart_version
  kube_state_metrics_enabled       = coalesce(var.enable_kube_state_metrics, var.kube_state_metrics.enabled)
  kube_state_metrics_chart_version = var.kube_state_metrics_chart_version != null ? var.kube_state_metrics_chart_version : var.kube_state_metrics.chart_version
  kube_state_metrics_chart_overrides = provider::deepmerge::mergo(
    {
      for key, value in {
        replicas            = var.kube_state_metrics.configs.replicas
        resources           = var.kube_state_metrics.configs.resources
        affinity            = var.kube_state_metrics.configs.affinity
        podDisruptionBudget = var.kube_state_metrics.configs.pod_disruption_budget
      } : key => value if value != null
    },
    var.kube_state_metrics.extra_configs,
  )
}
