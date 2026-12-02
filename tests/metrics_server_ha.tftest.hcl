mock_provider "helm" {}

run "metrics_server_omission_preserves_values" {
  command = plan
  module { source = "./modules/metrics-server" }
  assert {
    condition     = length(helm_release.metrics_server.values) == 1
    error_message = "Omitted HA controls must keep the original single values document."
  }
}

run "metrics_server_ha_preserves_security_and_resources" {
  command = plan
  module { source = "./modules/metrics-server" }
  variables {
    configs = {
      replicas              = 2
      pod_disruption_budget = { create = true, minAvailable = 1 }
      resources             = { requests = { cpu = "500m", memory = "512Mi" }, limits = { cpu = "2", memory = "1Gi" } }
      affinity              = { podAntiAffinity = { requiredDuringSchedulingIgnoredDuringExecution = [{ topologyKey = "kubernetes.io/hostname", labelSelector = { matchLabels = { "app.kubernetes.io/name" = "metrics-server" } } }] } }
    }
  }
  assert {
    condition     = jsondecode(helm_release.metrics_server.values[1]).replicas == 2 && jsondecode(helm_release.metrics_server.values[1]).pdb.minAvailable == 1 && jsondecode(helm_release.metrics_server.values[1]).resources.limits.memory == "1Gi" && yamldecode(helm_release.metrics_server.values[0]).apiService.create
    error_message = "HA overrides must preserve full-replica sizing and original API service/security values."
  }
}

run "metrics_server_zero_replicas_rejected" {
  command = plan
  module { source = "./modules/metrics-server" }
  variables { configs = { replicas = 0 } }
  expect_failures = [var.configs]
}
