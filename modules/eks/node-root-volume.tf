# Root volume for EKS managed node groups.
#
# The upstream node group module ignores `disk_size` when it builds its own launch template (the
# default), so without an explicit block device mapping nodes get the AMI default root volume:
# 20 GiB and unencrypted. This merges an encrypted mapping into every managed node group, encrypted
# with a customer managed KMS key that this module creates unless an existing key ARN is given.

data "aws_caller_identity" "node_root_volume" {
  count = local.node_root_volume_create_kms_key ? 1 : 0
}

data "aws_partition" "node_root_volume" {
  count = local.node_root_volume_create_kms_key ? 1 : 0
}

locals {
  node_root_volume = var.node_groups_root_volume

  node_root_volume_create_kms_key = (
    local.node_root_volume.enabled &&
    local.node_root_volume.encrypted &&
    local.node_root_volume.kms_key.arn == null
  )

  node_root_volume_kms_key_arn = !(local.node_root_volume.enabled && local.node_root_volume.encrypted) ? null : (
    local.node_root_volume.kms_key.arn != null ? local.node_root_volume.kms_key.arn : aws_kms_key.node_root_volume[0].arn
  )

  # Built with a filtered for expression rather than a conditional, so the disabled case is an empty
  # map of the same shape instead of a differently typed value.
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
    } : name => mapping if local.node_root_volume.enabled
  }
}

data "aws_iam_policy_document" "node_root_volume_kms" {
  count = local.node_root_volume_create_kms_key ? 1 : 0

  statement {
    sid       = "AccountAdministration"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.node_root_volume[0].partition}:iam::${data.aws_caller_identity.node_root_volume[0].account_id}:root"]
    }
  }

  # EKS managed node groups launch instances through EC2 Auto Scaling, which uses its service-linked
  # role to create the encrypted root volumes.
  statement {
    sid = "AutoScalingUseOfTheKey"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.node_root_volume[0].partition}:iam::${data.aws_caller_identity.node_root_volume[0].account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"]
    }
  }

  statement {
    sid       = "AutoScalingAttachmentOfPersistentResources"
    actions   = ["kms:CreateGrant"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.node_root_volume[0].partition}:iam::${data.aws_caller_identity.node_root_volume[0].account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"]
    }

    condition {
      test     = "Bool"
      variable = "kms:GrantIsForAWSResource"
      values   = ["true"]
    }
  }
}

resource "aws_kms_key" "node_root_volume" {
  count = local.node_root_volume_create_kms_key ? 1 : 0

  description             = "EBS root volumes of EKS cluster ${var.cluster_name} managed node groups"
  enable_key_rotation     = true
  deletion_window_in_days = local.node_root_volume.kms_key.deletion_window_in_days
  policy                  = data.aws_iam_policy_document.node_root_volume_kms[0].json
  tags                    = var.tags
}

resource "aws_kms_alias" "node_root_volume" {
  count = local.node_root_volume_create_kms_key ? 1 : 0

  name          = "alias/eks/${var.cluster_name}/node-root-volume"
  target_key_id = aws_kms_key.node_root_volume[0].key_id
}
