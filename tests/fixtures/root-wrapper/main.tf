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
  # Mirrors the root module default exactly: the variable is nullable, so passing null would not restore it.
  default = {
    disk_size                    = 50
    instance_types               = ["t3.medium", "t3a.medium"]
    capacity_type                = "ON_DEMAND"
    iam_role_additional_policies = { CloudWatchAgentServerPolicy = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy" }
    ami_type                     = "AL2023_x86_64_STANDARD"
  }
}

variable "node_groups_root_volume" {
  type    = any
  default = {}
}

# When true, node_groups_root_volume.kms_key.arn is replaced by the ARN of a key created here, which a plan
# cannot know: it proves key creation never depends on the ARN value.
variable "use_apply_time_kms_key_arn" {
  type    = bool
  default = false
}

resource "aws_kms_key" "external" {
  count = var.use_apply_time_kms_key_arn ? 1 : 0
}

locals {
  # A filtered for expression instead of a conditional: the two branches would be different object types.
  node_groups_root_volume = var.node_groups_root_volume == null ? null : merge(var.node_groups_root_volume, {
    for key, value in { kms_key = { create = false, arn = try(aws_kms_key.external[0].arn, null) } } :
    key => value if var.use_apply_time_kms_key_arn
  })
}

module "this" {
  source = "../../.."

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version
  vpc             = var.vpc
  node_groups     = var.node_groups
  karpenter       = var.karpenter

  node_groups_default     = var.node_groups_default
  node_groups_root_volume = local.node_groups_root_volume
}

output "node_root_volume_kms_key_arn" {
  value = module.this.node_root_volume_kms_key_arn
}
