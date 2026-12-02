locals {
  kube_state_metrics_chart_overrides = {
    for key, value in {
      replicas            = var.kube_state_metrics.replicas
      resources           = var.kube_state_metrics.resources
      affinity            = var.kube_state_metrics.affinity
      podDisruptionBudget = var.kube_state_metrics.pod_disruption_budget
    } : key => value if value != null
  }
}
