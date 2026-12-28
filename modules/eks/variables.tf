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
    enabled     = optional(bool, true)          # merge the root volume mapping into every managed node group; false keeps the AMI default volume
    device_name = optional(string, "/dev/xvda") # root device of the AMI; /dev/xvda for Amazon Linux 2023
    volume_size = optional(number, 50)          # GiB
    volume_type = optional(string, "gp3")
    encrypted   = optional(bool, true)
    kms_key = optional(object({
      arn                     = optional(string)     # existing customer managed key to use; null creates one in this module
      deletion_window_in_days = optional(number, 30) # for the key this module creates
    }), {})
  })
  default     = {}
  description = <<-EOT
    Root volume of EKS managed node group nodes. By default every node group gets an encrypted 50 GiB gp3
    root volume, encrypted with a customer managed KMS key that this module creates (with rotation enabled
    and a key policy for the EC2 Auto Scaling service-linked role). Pass kms_key.arn to use an existing key;
    its policy must allow AWSServiceRoleForAutoScaling the same way. A block_device_mappings value set in
    node_groups_default or on a node group takes precedence.
  EOT
}
