# Managed node group root volume: encrypted with a customer managed KMS key by default (node_groups_root_volume).
# Plans the real root module through the wrapper; under mocks the module-created key ARN is unknown at plan,
# so the default case asserts that it plans, and the other cases assert the known key value.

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

# Default: an encrypted root volume with a module-created customer managed key. Planning is the assertion.
run "default_creates_customer_managed_key" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }
}

run "existing_key_is_used_as_given" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = {
      kms_key = { arn = "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555" }
    }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == "arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555"
    error_message = "An existing key ARN must be used as given instead of creating a key."
  }
}

run "disabled_keeps_ami_default_volume" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = { enabled = false }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "No key may be used when the root volume mapping is disabled."
  }
}

run "unencrypted_creates_no_key" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_root_volume = { encrypted = false }
  }

  assert {
    condition     = output.node_root_volume_kms_key_arn == null
    error_message = "No key may be used when encryption is off."
  }
}

# A consumer-supplied node_groups_default without block_device_mappings, as most callers set, must still plan.
run "consumer_node_groups_default_still_plans" {
  command = plan

  module {
    source = "./tests/fixtures/root-wrapper"
  }

  variables {
    node_groups_default = {
      metadata_options = { http_tokens = "required", http_put_response_hop_limit = 1 }
    }
  }
}
