# Required arguments
variable "vpc_id" {
  type        = string
  description = "VPC id where to spin up the cluster."
}

variable "subnets" {
  type        = list(string)
  description = "VPC subnets. Most probably those are the private ones."
}

variable "cluster_name" {
  type        = string
  description = "Creating cluster name."
}

variable "cluster_version" {
  type        = string
  default     = "1.35"
  description = "Cluster version."
}

# Optional arguments

variable "node_security_group_additional_rules" {
  type    = any
  default = {}
}

variable "enable_irsa" {
  type        = bool
  default     = true
  description = "Whether or not to enable OpenID connect protocol."
  # Needed to attach iam roles to service accounts. Example usage is ingress controller setup.
  # https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_create_for-idp_oidc.html
}

variable "worker_groups" {
  description = "self_managed_node_group_defaults."
  type        = any
  default     = {}
}

variable "workers_group_defaults" {
  description = "Map of self-managed node group definitions to create."
  type        = any
  default     = {}
}

variable "node_groups" {
  description = "Map of EKS managed node group definitions to create"
  type        = any
  default = {
    default = {
      min_size       = 1
      max_size       = 2
      desired_size   = 1
      instance_types = ["t3.medium"]
      ami_type       = "AL2023_x86_64_STANDARD"
    }
  }
}


variable "node_groups_default" {
  description = "Map of EKS managed node group default configurations"
  type        = any
  default = {
    disk_size      = 50 # applies only to groups with use_custom_launch_template = false
    instance_types = ["t3.medium"]
    ami_type       = "AL2023_x86_64_STANDARD"
  }
}

variable "cluster_endpoint_public_access" {
  description = "When you create EKS, API server endpoint access default is public. When you use private this variable value should be equal false"
  type        = bool
  default     = true
}

variable "users" {
  type        = list(any)
  default     = []
  description = "List of users to open eks cluster api access"
}

variable "cluster_enabled_log_types" {
  description = "A list of the desired control plane logs to enable. For more information, see Amazon EKS Control Plane Logging documentation (https://docs.aws.amazon.com/eks/latest/userguide/control-plane-logs.html)"
  type        = list(string)
  default     = ["audit"]
}

variable "map_roles" {
  description = "Additional IAM roles to add to the aws-auth configmap."
  type = list(object({
    rolearn  = string
    username = string
    groups   = list(string)
  }))
  default = []
}

variable "region" {
  type        = string
  description = "AWS Region name."
}

variable "cluster_addons" {
  description = "Cluster addon configurations to enable."
  type        = any
  default     = {}
}

variable "enable_autoscaling_group_metrics" {
  description = "Whether to enable autoscaling group metrics."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags to attach to eks cluster."
  type        = any
  default     = {}
}

variable "node_groups_root_volume" {
  type = object({
    enabled     = optional(bool, false)         # opt-in in 3.x; merges the root volume mapping into managed node groups that build their own launch template
    device_name = optional(string, "/dev/xvda") # root device of the AMI; /dev/xvda for Amazon Linux 2023
    volume_size = optional(number, 50)          # GiB
    volume_type = optional(string, "gp3")
    encrypted   = optional(bool, true)
    kms_key = optional(object({
      create                  = optional(bool, true) # create a customer managed key in this module; set false and pass arn to use an existing key
      arn                     = optional(string)     # existing key ARN, used when create = false; may be known only at apply
      deletion_window_in_days = optional(number, 30) # for the key this module creates
    }), {})
  })
  default     = {}
  nullable    = false
  description = <<-EOT
    Root volume of EKS managed node group nodes. Off by default in 3.x; enabling it rolls the affected node
    groups once (see the 3.3.0 upgrade note). When enabled, every managed node group that builds its own
    launch template and sets no block_device_mappings (nor does node_groups_default) gets an encrypted 50 GiB
    gp3 root volume, encrypted with a customer managed KMS key this module creates (rotation on, usable only
    by the EC2 Auto Scaling service-linked role through EC2). Set kms_key = { create = false, arn = "..." } to use an existing key; its
    policy must let the EC2 Auto Scaling service-linked role use it. No key is created when no group uses it.
  EOT

  validation {
    condition     = !var.node_groups_root_volume.enabled || !var.node_groups_root_volume.encrypted || var.node_groups_root_volume.kms_key.create || var.node_groups_root_volume.kms_key.arn != null
    error_message = "node_groups_root_volume.kms_key.arn is required when kms_key.create = false."
  }

  validation {
    condition     = !(var.node_groups_root_volume.kms_key.create && var.node_groups_root_volume.kms_key.arn != null)
    error_message = "node_groups_root_volume.kms_key.arn is only used with kms_key.create = false; set create = false to use an existing key."
  }
}
