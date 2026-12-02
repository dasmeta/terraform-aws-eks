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
    create                    = false
    cluster_name              = "example"
    vpc                       = { link = { id = "vpc-example", private_subnet_ids = ["subnet-example"] } }
    enable_kube_state_metrics = true
    kube_state_metrics = {
      replicas              = 2
      pod_disruption_budget = { minAvailable = 1 }
      resources             = { requests = { memory = "128Mi" } }
    }
  }
  assert {
    condition     = jsondecode(helm_release.kube-state-metrics[0].values[0]).replicas == 2 && jsondecode(helm_release.kube-state-metrics[0].values[0]).podDisruptionBudget.minAvailable == 1
    error_message = "Root HA options must reach the already-owned exporter release."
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
    condition     = length(helm_release.kube-state-metrics[0].values) == 0
    error_message = "Omitted/null HA controls must preserve the existing exporter values."
  }
}

run "root_exporter_fractional_replicas_rejected" {
  command = plan
  variables {
    create             = false
    cluster_name       = "example"
    vpc                = { link = { id = "vpc-example", private_subnet_ids = ["subnet-example"] } }
    kube_state_metrics = { replicas = 1.5 }
  }
  expect_failures = [var.kube_state_metrics]
}
