# Wraps the real root module so `terraform test` can plan it.
#
# Pointing a run block's module at the repository root makes the root's own outputs ROOT outputs, and
# Terraform then rejects `cluster_token` for carrying a sensitive value without being annotated. Annotating
# it would propagate sensitivity to every consumer's outputs, so it is not a change to make for a test.
# Consuming the module here -- which is how it is actually used -- keeps those as child outputs and plans
# the real code with no copies to drift.

variable "cluster_name" {
  type = string
}

variable "cluster_version" {
  type = string
}

variable "vpc" {
  type = any
}

variable "node_groups" {
  type = any
}

variable "karpenter" {
  type = any
}

variable "node_groups_default" {
  type = any
  # Mirrors the root module default; passing null would replace it, since the variable is nullable.
  default = {
    instance_types = ["t3.medium", "t3a.medium"]
    capacity_type  = "ON_DEMAND"
    ami_type       = "AL2023_x86_64_STANDARD"
  }
}

variable "node_groups_root_volume" {
  type    = any
  default = {}
}

module "this" {
  source = "../../.."

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version
  vpc             = var.vpc
  node_groups     = var.node_groups
  karpenter       = var.karpenter

  node_groups_default     = var.node_groups_default
  node_groups_root_volume = var.node_groups_root_volume
}

output "node_root_volume_kms_key_arn" {
  value = module.this.node_root_volume_kms_key_arn
}
