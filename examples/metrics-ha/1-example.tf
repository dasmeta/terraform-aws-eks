module "example" {
  source       = "../.."
  cluster_name = "example"
  metrics_server = {
    replicas              = 2
    resources             = { requests = { cpu = "500m", memory = "512Mi" }, limits = { cpu = "2", memory = "1Gi" } }
    pod_disruption_budget = { create = true, minAvailable = 1 }
    affinity              = { podAntiAffinity = { requiredDuringSchedulingIgnoredDuringExecution = [{ topologyKey = "kubernetes.io/hostname", labelSelector = { matchLabels = { "app.kubernetes.io/name" = "metrics-server" } } }] } }
  }
  enable_kube_state_metrics = true
  kube_state_metrics = {
    replicas              = 2
    pod_disruption_budget = { minAvailable = 1 }
    affinity              = { podAntiAffinity = { requiredDuringSchedulingIgnoredDuringExecution = [{ topologyKey = "kubernetes.io/hostname", labelSelector = { matchLabels = { "app.kubernetes.io/name" = "kube-state-metrics" } } }] } }
  }
}
