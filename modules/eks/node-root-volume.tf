# Root volume for EKS managed node groups (opt-in: var.node_groups_root_volume.enabled).
#
# The upstream node group module ignores `disk_size` when it builds its own launch template (the
# default), so without an explicit block device mapping those nodes get the AMI default root volume:
# 20 GiB and unencrypted. When enabled, this merges an encrypted mapping into the managed node group
# defaults, encrypted with a customer managed KMS key that this module creates unless
# kms_key.create = false and an existing key ARN is given.

data "aws_caller_identity" "node_root_volume" {
  count = local.node_root_volume_create_kms_key ? 1 : 0
}

data "aws_partition" "node_root_volume" {
  count = local.node_root_volume_create_kms_key ? 1 : 0
}

locals {
  node_root_volume = var.node_groups_root_volume

  # Managed node groups that will actually use the mapping this module merges in. Mirrors how the upstream
  # module resolves each group: the group is created, builds its own launch template, and neither the
  # group nor node_groups_default sets block_device_mappings (a group or default value wins over ours).
  # Everything here comes from configuration, so key creation is decided at plan time.
  node_root_volume_groups = local.node_root_volume.enabled ? [
    for name, group in var.node_groups : name
    if try(group.create, true) &&
    try(group.use_custom_launch_template, var.node_groups_default.use_custom_launch_template, true) &&
    try(group.create_launch_template, var.node_groups_default.create_launch_template, true) &&
    # Test for the attribute name, not its value: a mapping may carry a KMS ARN known only at apply, and
    # can() on an unknown value is itself unknown, which would make the key's count unknown.
    !contains(keys(group), "block_device_mappings") &&
    !contains(try(keys(var.node_groups_default), []), "block_device_mappings") # node_groups_default may be null
  ] : []

  node_root_volume_in_use    = length(local.node_root_volume_groups) > 0
  node_root_volume_encrypted = local.node_root_volume_in_use && local.node_root_volume.encrypted

  # kms_key.create is a plain bool, so the count never depends on an ARN that is known only at apply.
  node_root_volume_create_kms_key = local.node_root_volume_encrypted && local.node_root_volume.kms_key.create

  node_root_volume_kms_key_arn = !local.node_root_volume_encrypted ? null : (
    local.node_root_volume.kms_key.create ? aws_kms_key.node_root_volume[0].arn : local.node_root_volume.kms_key.arn
  )

  # Built with a filtered for expression rather than a conditional, so the unused case is an empty map of
  # the same shape. Merged into the defaults only when a group uses it, so disabling leaves the defaults
  # exactly as they were before this feature.
  node_root_volume_block_device_mappings = {
    for name, mapping in {
      root = {
        device_name = local.node_root_volume.device_name
        ebs = {
          volume_size           = local.node_root_volume.volume_size
          volume_type           = local.node_root_volume.volume_type
          encrypted             = local.node_root_volume.encrypted
          kms_key_id            = local.node_root_volume_kms_key_arn
          delete_on_termination = true
        }
      }
    } : name => mapping if local.node_root_volume_in_use
  }

  node_root_volume_defaults = local.node_root_volume_in_use ? { block_device_mappings = local.node_root_volume_block_device_mappings } : {}
}

# Key use is limited to the identity that launches managed node group instances, the EC2 Auto Scaling
# service-linked role, and only through EC2 in this account. The role is matched with an aws:PrincipalArn
# condition rather than named as the principal: KMS rejects a policy whose principal does not exist yet,
# while conditions are not resolved, so the policy is valid before AWSServiceRoleForAutoScaling is created.
# Written with jsonencode rather than aws_iam_policy_document so the exact policy is visible in the plan.
locals {
  node_root_volume_account_id = try(data.aws_caller_identity.node_root_volume[0].account_id, null)
  node_root_volume_kms_use_condition = !local.node_root_volume_create_kms_key ? null : {
    StringEquals = {
      "kms:CallerAccount" = local.node_root_volume_account_id
      "kms:ViaService"    = "ec2.${var.region}.amazonaws.com"
    }
    ArnEquals = {
      "aws:PrincipalArn" = "arn:${try(data.aws_partition.node_root_volume[0].partition, "aws")}:iam::${local.node_root_volume_account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"
    }
  }
  node_root_volume_kms_policy = !local.node_root_volume_create_kms_key ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AccountAdministration"
        Effect    = "Allow"
        Principal = { AWS = "arn:${data.aws_partition.node_root_volume[0].partition}:iam::${local.node_root_volume_account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AutoScalingUseThroughEC2"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:DescribeKey",
        ]
        Resource  = "*"
        Condition = local.node_root_volume_kms_use_condition
      },
      {
        Sid       = "AutoScalingGrantsForAttachedVolumes"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = "kms:CreateGrant"
        Resource  = "*"
        Condition = merge(local.node_root_volume_kms_use_condition, {
          Bool = { "kms:GrantIsForAWSResource" = "true" }
        })
      },
    ]
  })
}

resource "aws_kms_key" "node_root_volume" {
  count = local.node_root_volume_create_kms_key ? 1 : 0

  description             = "EBS root volumes of EKS cluster ${var.cluster_name} managed node groups"
  enable_key_rotation     = true
  deletion_window_in_days = local.node_root_volume.kms_key.deletion_window_in_days
  policy                  = local.node_root_volume_kms_policy
  tags                    = var.tags
}

resource "aws_kms_alias" "node_root_volume" {
  count = local.node_root_volume_create_kms_key ? 1 : 0

  name          = "alias/eks/${var.cluster_name}/node-root-volume"
  target_key_id = aws_kms_key.node_root_volume[0].key_id
}
