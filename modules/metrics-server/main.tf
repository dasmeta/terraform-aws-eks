/**
 * # Installs metrics-server helm chart
 */

locals {
  chart_overrides = {
    for key, value in {
      replicas  = var.configs.replicas
      resources = var.configs.resources
      affinity  = var.configs.affinity
      pdb       = var.configs.pod_disruption_budget
    } : key => value if value != null
  }
}

resource "helm_release" "metrics_server" {
  name       = var.name
  repository = "oci://registry-1.docker.io/bitnamicharts"
  chart      = "metrics-server"
  version    = var.chart_version
  namespace  = "kube-system"

  values = concat(
    [file("${path.module}/values.yaml")],
    length(local.chart_overrides) == 0 ? [] : [jsonencode(local.chart_overrides)],
    length(keys(var.extra_configs)) == 0 ? [] : [jsonencode(var.extra_configs)],
  )
}
