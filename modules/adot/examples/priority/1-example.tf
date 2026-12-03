module "collector" {
  source = "../.."

  cluster_name                = "example-cluster"
  eks_oidc_root_ca_thumbprint = "replace-with-cluster-thumbprint"
  oidc_provider_arn           = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.eu-west-1.amazonaws.com/id/EXAMPLE"
  region                      = "eu-west-1"
  adot_config = {
    priority_class_name    = "medium" # Must already exist in the cluster.
    accept_namespace_regex = "(apps)"
  }
}
