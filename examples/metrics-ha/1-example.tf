module "example" {
  source       = "../.."
  cluster_name = "example"
  metrics_server = {
    configs = {
      replicas              = 2
      resources             = { requests = { cpu = "500m", memory = "512Mi" }, limits = { cpu = "2", memory = "1Gi" } }
      pod_disruption_budget = { create = true, minAvailable = 1 }
      affinity              = { podAntiAffinity = { requiredDuringSchedulingIgnoredDuringExecution = [{ topologyKey = "kubernetes.io/hostname", labelSelector = { matchLabels = { "app.kubernetes.io/name" = "metrics-server" } } }] } }
    }
  }
  kube_state_metrics = {
    enabled = true
    configs = {
      resources = { requests = { cpu = "100m", memory = "128Mi" } }
    }
  }
}
