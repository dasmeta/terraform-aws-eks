mock_provider "aws" {
  mock_data "aws_eks_cluster" {
    defaults = {
      identity = [{ oidc = [{ issuer = "https://oidc.eks.eu-west-1.amazonaws.com/id/EXAMPLE" }] }]
    }
  }
}
mock_provider "helm" {}
mock_provider "kubernetes" {}
mock_provider "kubectl" {}

variables {
  cluster_name                = "test-cluster"
  eks_oidc_root_ca_thumbprint = "test-thumbprint"
  oidc_provider_arn           = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.eu-west-1.amazonaws.com/id/EXAMPLE"
  region                      = "eu-west-1"
  adot_version                = "v0.0.0-test"
}

run "default_has_no_priority_override" {
  command = plan
  assert {
    condition     = length(helm_release.adot-collector.values) == 1
    error_message = "Default callers must keep their original single values document."
  }
}

run "priority_preserves_generated_config" {
  command = plan
  variables {
    adot_config = {
      priority_class_name    = "medium"
      accept_namespace_regex = "(apps)"
      additional_metrics     = ["custom_metric"]
    }
  }
  assert {
    condition     = length(helm_release.adot-collector.values) == 2
    error_message = "Priority must be appended without replacing generated values."
  }
  assert {
    condition     = yamldecode(helm_release.adot-collector.values[1]).adotCollector.daemonSet.priorityClassName == "medium"
    error_message = "The configured priority must reach the collector."
  }
  assert {
    condition     = strcontains(helm_release.adot-collector.values[0], "(apps)") && strcontains(helm_release.adot-collector.values[0], "custom_metric") && yamldecode(helm_release.adot-collector.values[0]).adotCollector.daemonSet.resources.requests.memory == "200Mi"
    error_message = "Namespace filtering, metrics and resource requests must be retained."
  }
}

run "priority_preserves_custom_values" {
  command = plan
  variables {
    adot_config = {
      priority_class_name = "medium"
      helm_values         = "customSetting: preserved\n"
    }
  }
  assert {
    condition     = helm_release.adot-collector.values[0] == "customSetting: preserved\n" && yamldecode(helm_release.adot-collector.values[1]).adotCollector.daemonSet.priorityClassName == "medium"
    error_message = "Custom values must be preserved alongside the priority override."
  }
}
