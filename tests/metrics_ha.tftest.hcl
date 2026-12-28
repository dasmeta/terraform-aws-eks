mock_provider "helm" {}
mock_provider "aws" {
  mock_data "aws_eks_cluster" {
    defaults = {
      name                  = "example"
      endpoint              = "https://example.invalid"
      version               = "1.35"
      identity              = [{ oidc = [{ issuer = "https://oidc.eks.eu-central-1.amazonaws.com/id/EXAMPLE" }] }]
      certificate_authority = [{ data = "ZXhhbXBsZQ==" }]
    }
  }

  mock_data "aws_caller_identity" { defaults = { account_id = "123456789012", arn = "arn:aws:iam::123456789012:user/example" } }
  mock_data "aws_region" { defaults = { name = "eu-central-1", region = "eu-central-1" } }
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
}
mock_provider "kubernetes" {}
mock_provider "kubectl" {}

# Disable unrelated add-ons whose legacy count does not follow create=false.
variables {
  keda              = { enabled = false }
  enable_ebs_driver = false
}

run "root_exporter_ha_reaches_existing_release" {
  command = plan
  variables {
    create       = false
    cluster_name = "example"
    vpc          = { link = { id = "vpc-example", private_subnet_ids = ["subnet-example"] } }
    kube_state_metrics = {
      enabled       = true
      name          = "example-exporter"
      chart_version = "7.8.2"
      configs = {
        replicas              = 2
        pod_disruption_budget = { minAvailable = 1 }
        resources             = { requests = { memory = "128Mi", cpu = "100m" } }
      }
      extra_configs = {
        resources       = { requests = { memory = "256Mi" } }
        metricAllowlist = ["kube_pod_info"]
      }
    }
  }
  assert {
    condition     = helm_release.kube-state-metrics[0].name == "example-exporter" && helm_release.kube-state-metrics[0].version == "7.8.2"
    error_message = "Grouped release identity settings must reach the exporter."
  }

  assert {
    condition     = jsondecode(helm_release.kube-state-metrics[0].values[0]).replicas == 2 && jsondecode(helm_release.kube-state-metrics[0].values[0]).podDisruptionBudget.minAvailable == 1 && jsondecode(helm_release.kube-state-metrics[0].values[0]).resources.requests.memory == "256Mi" && jsondecode(helm_release.kube-state-metrics[0].values[0]).resources.requests.cpu == "100m"
    error_message = "Common chart values must reach the exporter with caller overrides merged last."
  }

  assert {
    condition     = one(jsondecode(helm_release.kube-state-metrics[0].values[0]).metricAllowlist) == "kube_pod_info" && length(helm_release.kube-state-metrics[0].set_list) == 0
    error_message = "The caller's allowlist must override the default Helm setting."
  }
}

run "root_exporter_null_preserves_defaults" {
  command = plan
  variables {
    create                    = false
    cluster_name              = "example"
    vpc                       = { link = { id = "vpc-example", private_subnet_ids = ["subnet-example"] } }
    enable_kube_state_metrics = true
    kube_state_metrics        = null
  }
  assert {
    condition     = length(helm_release.kube-state-metrics[0].values) == 0 && helm_release.kube-state-metrics[0].name == "kube-state-metrics" && helm_release.kube-state-metrics[0].version == "7.8.1" && contains(one(helm_release.kube-state-metrics[0].set_list).value, "kube_deployment_status_replicas_available")
    error_message = "Omitted/null HA controls must preserve the existing exporter values."
  }
}

run "root_exporter_fractional_replicas_rejected" {
  command = plan
  variables {
    create             = false
    cluster_name       = "example"
    vpc                = { link = { id = "vpc-example", private_subnet_ids = ["subnet-example"] } }
    kube_state_metrics = { configs = { replicas = 1.5 } }
  }
  expect_failures = [var.kube_state_metrics]
}

run "legacy_metrics_inputs_preserve_precedence" {
  command = plan
  variables {
    create                           = false
    cluster_name                     = "example"
    vpc                              = { link = { id = "vpc-example", private_subnet_ids = ["subnet-example"] } }
    enable_metrics_server            = false
    metrics_server_name              = ""
    metrics_server_chart_version     = "7.4.12"
    enable_kube_state_metrics        = true
    kube_state_metrics_chart_version = "7.8.1"
    metrics_server                   = { name = "ignored", chart_version = "7.4.13" }
    kube_state_metrics               = { enabled = false, chart_version = "7.8.2" }
  }

  assert {
    condition     = var.metrics_server.enabled && local.metrics_server_name == "" && local.metrics_server_chart_version == "7.4.12"
    error_message = "Legacy name and version must win. The old metrics-server toggle must keep its established behavior."
  }

  assert {
    condition     = helm_release.kube-state-metrics[0].version == "7.8.1"
    error_message = "Legacy kube-state-metrics enable and version settings must win."
  }
}

run "legacy_exporter_disable_wins" {
  command = plan
  variables {
    create                    = false
    cluster_name              = "example"
    vpc                       = { link = { id = "vpc-example", private_subnet_ids = ["subnet-example"] } }
    enable_kube_state_metrics = false
    kube_state_metrics        = { enabled = true }
  }

  assert {
    condition     = length(helm_release.kube-state-metrics) == 0
    error_message = "The explicit legacy false value must take precedence over the grouped exporter setting."
  }
}
