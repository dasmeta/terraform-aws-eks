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

# Where to put the ARN of a key created here, which a plan cannot know: "kms_key" (node_groups_root_volume
# .kms_key.arn), "group_mapping" (a group's own block_device_mappings) or "default_mapping"
# (node_groups_default.block_device_mappings). Proves key creation never depends on an ARN's value.
variable "apply_time_kms_key_arn_in" {
  type    = string
  default = ""
}

resource "aws_kms_key" "external" {
  count = var.apply_time_kms_key_arn_in == "" ? 0 : 1
}

locals {
  apply_time_kms_key_arn = try(aws_kms_key.external[0].arn, null)
  apply_time_mapping = {
    xvda = { device_name = "/dev/xvda", ebs = { volume_size = 80, volume_type = "gp3", encrypted = true, kms_key_id = local.apply_time_kms_key_arn } }
  }

  # Filtered for expressions instead of conditionals: the branches would be different object types.
  node_groups_root_volume = var.node_groups_root_volume == null ? null : merge(var.node_groups_root_volume, {
    for key, value in { kms_key = { create = false, arn = local.apply_time_kms_key_arn } } :
    key => value if var.apply_time_kms_key_arn_in == "kms_key"
  })
  node_groups = merge(var.node_groups, {
    for name, group in { custom = { min_size = 1, max_size = 1, desired_size = 1, block_device_mappings = local.apply_time_mapping } } :
    name => group if var.apply_time_kms_key_arn_in == "group_mapping"
  })
  node_groups_default = var.node_groups_default == null ? null : merge(var.node_groups_default, {
    for key, value in { block_device_mappings = local.apply_time_mapping } :
    key => value if var.apply_time_kms_key_arn_in == "default_mapping"
  })
}

module "this" {
  source = "../../.."

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version
  vpc             = var.vpc
  node_groups     = local.node_groups
  karpenter       = var.karpenter

  node_groups_default     = local.node_groups_default
  node_groups_root_volume = local.node_groups_root_volume
}

output "node_root_volume_kms_key_arn" {
  value = module.this.node_root_volume_kms_key_arn
}
