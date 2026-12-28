# Managed node group root volume (node_groups_root_volume), planned through the real root module.
#
# These runs assert the module's own decisions through its output. The launch template each group actually
# gets lives in a nested upstream module that assertions cannot reach, so tests/node-root-volume/check.py
# re-runs this file with -json -verbose and asserts every run's planned launch templates, node groups and
# KMS resources. Keep run names in step with that script.

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }
  mock_data "aws_region" {
    defaults = {
      name   = "eu-central-1"
      region = "eu-central-1"
    }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111111111111"
      arn        = "arn:aws:iam::111111111111:user/example"
      user_id    = "AIDAEXAMPLEEXAMPLE"
    }
  }

  # The upstream eks module resolves the caller's session context; a placeholder string is not a valid ARN.
  mock_data "aws_iam_session_context" {
    defaults = {
      issuer_arn  = "arn:aws:iam::111111111111:role/example"
      issuer_name = "example"
    }
  }
}
mock_provider "helm" {}
mock_provider "kubectl" {}
mock_provider "kubernetes" {}

variables {
  cluster_name    = "test-node-root-volume"
  cluster_version = "1.35"
  vpc = {
    link = {
      id                 = "vpc-00000000000000000"
      private_subnet_ids = ["subnet-00000000000000001", "subnet-00000000000000002"]
    }
  }
  node_groups = {
    default = { min_size = 2, max_size = 2, desired_size = 2 }
  }
  karpenter = {
    enabled = true
  }
}

run "default_is_opt_in" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper-module-defaults"
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "The feature is opt-in: no key may be used by default."
  }
}

run "null_input_uses_defaults" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = null
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "An explicit null must behave like the default (off)."
  }
}

run "enabled_creates_module_key" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = { enabled = true, kms_key = null } # null nested object falls back to its defaults
  }

  # Make the module-created key's ARN known at plan, so the launch template's kms_key_id can be asserted.
  override_resource {
    target          = module.this.module.eks-cluster[0].aws_kms_key.node_root_volume[0]
    override_during = plan
    values = {
      arn    = "arn:aws:kms:eu-central-1:111111111111:key/00000000-0000-0000-0000-00000000c0de"
      key_id = "00000000-0000-0000-0000-00000000c0de"
    }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == "arn:aws:kms:eu-central-1:111111111111:key/00000000-0000-0000-0000-00000000c0de"
    error_message = "The module-created key must encrypt the root volumes."
  }
}

run "existing_key_is_used_as_given" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = {
      enabled = true
      kms_key = { create = false, arn = "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555" }
    }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555"
    error_message = "An existing key ARN must be used as given."
  }
}

# The ARN comes from a key created in the wrapper, unknown at plan. Planning at all is the assertion: key
# creation must not depend on the ARN (no "Invalid count argument").
run "apply_time_key_arn_still_plans" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume   = { enabled = true }
    apply_time_kms_key_arn_in = "kms_key"
  }
}

# A group's own mapping carries an ARN known only at apply: the group keeps its mapping, the default group
# still uses the module key, and planning at all proves the key's count is known.
run "apply_time_arn_in_group_mapping_still_plans" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume   = { enabled = true, kms_key = { create = false, arn = "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555" } }
    apply_time_kms_key_arn_in = "group_mapping"
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555"
    error_message = "The group without its own mapping still uses the configured key."
  }
}

run "apply_time_arn_in_default_mapping_still_plans" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume   = { enabled = true }
    apply_time_kms_key_arn_in = "default_mapping"
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "A node_groups_default mapping replaces the module's, so no key may be created."
  }
}

run "unencrypted_uses_no_key" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = { enabled = true, encrypted = false }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "No key may be used when encryption is off."
  }
}

run "no_managed_groups_creates_no_key" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups             = {}
    node_groups_root_volume = { enabled = true }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "No key may be created without a managed node group to use it."
  }
}

run "default_mapping_override_wins" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = { enabled = true }
    node_groups_default = {
      ami_type = "AL2023_x86_64_STANDARD"
      block_device_mappings = {
        xvda = { device_name = "/dev/xvda", ebs = { volume_size = 30, volume_type = "gp3", encrypted = true } }
      }
    }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "A node_groups_default mapping replaces the module's, so no key may be created."
  }
}

run "group_mapping_override_wins" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = { enabled = true, kms_key = { create = false, arn = "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555" } }
    node_groups = {
      default = { min_size = 1, max_size = 1, desired_size = 1 }
      custom = {
        min_size = 1, max_size = 1, desired_size = 1
        block_device_mappings = {
          xvda = { device_name = "/dev/xvda", ebs = { volume_size = 80, volume_type = "gp3", encrypted = true } }
        }
      }
    }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn != null
    error_message = "The group without its own mapping still uses the module's key."
  }
}

run "only_overridden_groups_create_no_key" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = { enabled = true }
    node_groups = {
      custom = {
        min_size = 1, max_size = 1, desired_size = 1
        block_device_mappings = {
          xvda = { device_name = "/dev/xvda", ebs = { volume_size = 80, volume_type = "gp3", encrypted = true } }
        }
      }
    }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "No key may be created when every group overrides the mapping."
  }
}

# node_groups_default is nullable: an explicit null must still plan with the feature on, and the group
# (no mapping of its own) uses the module key.
run "null_node_groups_default_still_plans" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = { enabled = true, kms_key = { create = false, arn = "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555" } }
    node_groups_default     = null
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555"
    error_message = "With node_groups_default = null the group still uses the configured key."
  }
}

# Groups that let EKS build the launch template keep disk_size = 50, with or without the feature.
run "eks_launch_template_keeps_disk_size_when_off" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper-module-defaults"
  }

  variables {
    node_groups = {
      default = { min_size = 1, max_size = 1, desired_size = 1, use_custom_launch_template = false }
    }
  }
}

run "eks_launch_template_keeps_disk_size_when_on" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper-module-defaults"
  }

  variables {
    node_groups_root_volume = { enabled = true }
    node_groups = {
      default = { min_size = 1, max_size = 1, desired_size = 1, use_custom_launch_template = false }
    }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "A group without a custom launch template cannot use the mapping, so no key may be created."
  }
}
