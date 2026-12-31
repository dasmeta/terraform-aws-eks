variable "create" {
  type        = bool
  default     = true
  description = "Whether to create cluster and other resources or not"
}

#EKS
variable "cluster_name" {
  type        = string
  description = "Creating eks cluster name."
}

variable "manage_aws_auth" {
  type    = bool
  default = true
}

variable "worker_groups" {
  type        = any
  default     = {}
  description = "Worker groups."
}

variable "node_groups" {
  description = <<-EOT
    Map of EKS managed node group definitions to create.

    These nodes exist to host the cluster's own control components -- the karpenter controller, coredns, CSI
    controllers -- not application workloads. Karpenter provisions everything else, and by default this group
    is tainted so applications land there instead (see var.node_groups_system_taint).

    Defaults are sized for that job:
      - min/desired 2, spread across availability zones. The karpenter chart requires each of its 2 replicas
        on a SEPARATE node in a SEPARATE zone, and karpenter-provisioned nodes are ineligible to host it, so
        fewer than 2 nodes here makes a highly available controller impossible regardless of cluster size.
      - t3.medium as a cost-appropriate default for the common case. See the sizing note below; the one type
        that does NOT work is t3.small.
      - max 2, equal to desired. Nothing scales this group on its own -- karpenter does not manage managed
        node groups and no cluster autoscaler runs alongside it -- so the node count stays at desired_size
        and a ceiling above it is only ever used by EKS to surge during a rolling replacement. Production
        clusters in the fleet run max equal to desired, including at 1/1/1, with no node group upgrade
        problems, so the surge is not needed in practice. The consequence to know: a rolling replacement
        dips to a single node, so one karpenter replica is Pending until the new node joins. The surviving
        replica keeps reconciling throughout. Raise to 3 to keep both replicas schedulable during a
        replacement, at the cost of one node's headroom you otherwise never use.

    SIZING. System nodes carry a small, steady load: one karpenter replica, one coredns, a CSI controller and
    the DaemonSets. Measured karpenter controller CPU across a real fleet scales at roughly 3m per cluster
    node t3.medium sustains 400m before credits are consumed, and
    the rest of the system pods take ~250m, so the default holds comfortably to roughly 50 cluster nodes.

    Above that, or if you observe CPU credit exhaustion on these nodes, move to a non-burstable type:

      node_groups_default = { instance_types = ["c6a.large", "c6i.large"] }

    Do NOT use t3.small. It fails on two hard limits regardless of load: the VPC CNI allows only 11 pods on it
    ((3 ENIs x (4 IPs - 1)) + 2), and the DaemonSets alone take about 5 of those; and its 2 GiB leaves roughly
    1.5 GiB allocatable, which cannot hold the karpenter memory limit plus coredns, the CSI controller and the
    DaemonSets. t3.medium gives 17 pods and 4 GiB, which fits with headroom.
  EOT
  type        = any
  default = {
    default = {
      min_size                     = 2
      max_size                     = 2
      desired_size                 = 2
      instance_types               = ["t3.medium", "t3a.medium"]
      capacity_type                = "ON_DEMAND"
      ami_type                     = "AL2023_x86_64_STANDARD"
      iam_role_additional_policies = { CloudWatchAgentServerPolicy = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy" }
    }
  }
}

variable "node_security_group_additional_rules" {
  type = any
  default = {
    ingress_cluster_10250 = {
      description = "Metric server to node groups"
      protocol    = "tcp"
      from_port   = 10250
      to_port     = 10250
      type        = "ingress"
      self        = true
    }
  }
}

variable "node_groups_default" {
  description = <<-EOT
    Map of EKS managed node group default configurations, applied to every entry in var.node_groups.
    See var.node_groups for the instance sizing rationale and when to move off the default type.
  EOT
  type        = any
  default = {
    disk_size                    = 50 # applies only to groups with use_custom_launch_template = false; see node_groups_root_volume
    instance_types               = ["t3.medium", "t3a.medium"]
    capacity_type                = "ON_DEMAND"
    iam_role_additional_policies = { CloudWatchAgentServerPolicy = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy" }
    ami_type                     = "AL2023_x86_64_STANDARD"
  }
}

variable "node_groups_system_taint" {
  type = object({
    enabled = optional(bool, true)                   # whether to taint managed node groups so only cluster-critical components run there
    key     = optional(string, "CriticalAddonsOnly") # the conventional key; karpenter, coredns and the EBS CSI controller all tolerate it out of the box
    value   = optional(string, "true")               # taint value
    effect  = optional(string, "NO_SCHEDULE")        # NO_SCHEDULE keeps new pods off without evicting anything already running
  })
  default     = {}
  description = <<-EOT
    Reserves the EKS managed node groups for cluster-critical components by tainting them, so application
    workloads are provisioned by karpenter onto dedicated capacity instead of crowding onto the small system
    nodes. This is the setting most often forgotten, and forgetting it is how application
    pods end up starving the karpenter controller on a 2-node group.

    ONLY APPLIED WHEN KARPENTER IS ENABLED. Without karpenter there is nowhere else for workloads to run, so
    tainting the only node groups would leave the cluster unable to schedule anything.

    It is also skipped for any node group that already declares its own `taints`, so an explicit choice always
    wins.

    Components that tolerate this key by default and therefore stay on system nodes: the karpenter controller,
    the EKS coredns addon, and the EBS CSI controller. Everything else -- ingress controllers, cert-manager,
    external-dns, keda, service mesh -- moves to karpenter-provisioned capacity, which is the intent.

    Set enabled = false for development or test clusters where the isolation is not worth the extra capacity,
    or where karpenter is enabled but you want workloads to be able to fall back onto the system group.
  EOT
}

variable "workers_group_defaults" {
  type = any

  default = {
    launch_template_use_name_prefix = true
    launch_template_name            = "default"
    root_volume_type                = "gp3"
    root_volume_size                = 50
  }
  description = "Worker group defaults."
}

variable "users" {
  type        = list(any)
  default     = []
  description = "List of users to open eks cluster api access"
}

variable "enable_autoscaling_group_metrics" {
  description = "Whether to enable autoscaling group metrics."
  type        = bool
  default     = false
}

# ALB-INGRESS-CONTROLLER
variable "alb_load_balancer_controller" {
  type = object({
    enabled            = optional(bool, true)  # Whether alb ingress/load-balancer controller enabled, note that alb load balancer will be created also when nginx_ingress_controller_config.enabled=true as nginx loadbalancer service needs it
    enable_waf_for_alb = optional(bool, false) # Enables WAF and WAF V2 addons for ALB
    chart = optional(object({
      version    = optional(string, "3.3.0")                            # Chart version to install
      repository = optional(string, "https://aws.github.io/eks-charts") # Chart repository URL, ignored when name is a direct packaged-chart URL
      name       = optional(string, "aws-load-balancer-controller")     # Chart name or a direct packaged-chart URL ending with .tgz
    }), {})
    image = optional(object({
      repository = optional(string, null) # Optional controller image repository override; when null, the chart default image is used
      tag        = optional(string, null) # Optional controller image tag override; when null, the chart default tag is used
    }), {})
    iam = optional(object({
      policy_name           = optional(string, null)                              # Optional IAM policy name override
      policy_description    = optional(string, null)                              # Optional IAM policy description override
      role_name             = optional(string, null)                              # Optional IAM role name override
      attachment_method     = optional(string, "service_account_role_annotation") # IAM role attachment mode: service_account_role_annotation or pod_identity_association; set null to manage the association externally
      use_descriptive_names = optional(bool, false)                               # When true, generate descriptive names instead of legacy cluster-based defaults
      propagation_delay     = optional(string, "15s")                             # How long to wait after the role/policy/association are created before installing the chart, so the first controller pod does not start against not-yet-effective IAM. Set "0s" to skip.
    }), {})
    configs = optional(any, {}) # Allows to pass additional helm chart configs
  })
  default     = {}
  description = "Aws alb ingress/load-balancer controller configs."

  validation {
    condition = contains(
      ["service_account_role_annotation", "pod_identity_association", null],
      try(var.alb_load_balancer_controller.iam.attachment_method, "service_account_role_annotation")
    )
    error_message = "alb_load_balancer_controller.iam.attachment_method must be service_account_role_annotation, pod_identity_association, or null for an externally managed association."
  }
}

# FLUENT-BIT

variable "fluent_bit_configs" {
  type = object({
    enabled               = optional(string, false) # before default was `true`, we disable fluentbit by default as we are now using separate grafana stack setup module as k8s metric/log/trace collection tools
    fluent_bit_name       = optional(string, "")
    log_group_name        = optional(string, "")
    system_log_group_name = optional(string, "")
    log_retention_days    = optional(number, 90)
    values_yaml           = optional(string, "")
    s3_permission         = optional(bool, false)
    configs = optional(object({
      inputs                     = optional(string, "")
      filters                    = optional(string, "")
      outputs                    = optional(string, "")
      cloudwatch_outputs_enabled = optional(bool, true)
    }), {})
    drop_namespaces        = optional(list(string), [])
    log_filters            = optional(list(string), [])
    additional_log_filters = optional(list(string), [])
    kube_namespaces        = optional(list(string), [])
    image_pull_secrets     = optional(list(string), [])
  })
  default = {
    enabled               = false
    fluent_bit_name       = ""
    log_group_name        = ""
    system_log_group_name = ""
    log_retention_days    = 90
    values_yaml           = ""
    image_pull_secrets    = []
    s3_permission         = false
    configs = {
      inputs                     = ""
      outputs                    = ""
      filters                    = ""
      cloudwatch_outputs_enabled = true # whether to disable default cloudwatch exporter/output
    }
    drop_namespaces = [
      "kube-system",
      "opentelemetry-operator-system",
      "adot",
      "cert-manager",
      "opentelemetry.*",
      "meta.*",
    ]
    log_filters = [
      "kube-probe",
      "health",
      "prometheus",
      "liveness"
    ]
    additional_log_filters = [
      "ELB-HealthChecker",
      "Amazon-Route53-Health-Check-Service",
    ]
    kube_namespaces = [
      "kube.*",
      "meta.*",
      "adot.*",
      "devops.*",
      "cert-manager.*",
      "git.*",
      "opentelemetry.*",
      "stakater.*",
      "renovate.*"
    ]
  }
  description = "Fluent Bit configs"
}

variable "enable_metrics_server" {
  type        = bool
  default     = null
  description = "Deprecated: use metrics_server.enabled. This legacy flag has no effect."
}

variable "metrics_server_name" {
  type        = string
  default     = null
  description = "Deprecated: use metrics_server.name. Takes precedence when set."
}

variable "metrics_server_chart_version" {
  type        = string
  default     = null
  description = "Deprecated: use metrics_server.chart_version. Takes precedence when set."
}

variable "cluster_endpoint_public_access" {
  type    = bool
  default = true
}

variable "external_secrets" {
  description = "External Secrets Operator configuration. The controller authenticates to AWS through EKS Pod Identity (default) or IRSA and holds no Secrets Manager access itself; it may only assume the per-store roles created by the external-secret-store module (role chaining), so no IAM users or static access keys are involved."
  type = object({
    enabled   = optional(bool, true)            # whether to install the operator at all
    namespace = optional(string, "kube-system") # namespace the controller is installed into
    chart = optional(object({
      name       = optional(string, "external-secrets")                   # chart name, or a full https .tgz URL for a direct/private archive
      repository = optional(string, "https://charts.external-secrets.io") # helm repo URL; ignored when name is a .tgz URL
      version    = optional(string, "2.8.0")                              # chart version; 2.8.0 ships the external-secrets.io/v1 API
    }), {})
    image = optional(object({
      registry   = optional(string, null) # registry host to prepend, e.g. a private mirror; unset keeps the chart default
      repository = optional(string, null) # image repository path without the registry host; unset keeps the chart default
      tag        = optional(string, null) # image tag; unset keeps the chart default
    }), {})
    iam = optional(object({
      role_name              = optional(string, null)                       # override for the controller's base IAM role name; defaults to external-secrets-<cluster>-<region>
      attachment_method      = optional(string, "pod_identity_association") # how the controller SA gets its role: pod_identity_association or service_account_role_annotation (IRSA)
      store_role_name_prefix = optional(string, "external-secrets-store-")  # prefix of the per-store roles the controller may assume; must match the external-secret-store module
    }), {})
    service_account_name = optional(string, "external-secrets") # service account the controller runs as
    values               = optional(any, {})                    # helm values map for the release
    extra_values         = optional(any, {})                    # extra helm values merged last, highest precedence
  })
  default = {}

  validation {
    condition     = contains(["pod_identity_association", "service_account_role_annotation"], var.external_secrets.iam.attachment_method)
    error_message = "external_secrets.iam.attachment_method must be pod_identity_association or service_account_role_annotation."
  }
}

variable "enable_external_secrets" {
  type        = bool
  description = "Whether to enable external-secrets operator"
  default     = true
}

variable "external_secrets_namespace" {
  type        = string
  description = "Deprecated: use `external_secrets.namespace`. Kept for backward compatibility; when set it takes precedence. Defaults to null so the grouped variable applies."
  default     = null
}

variable "external_secrets_chart_version" {
  type        = string
  description = "Deprecated: use `external_secrets.chart.version`. Kept for backward compatibility (the staged upgrade runbook pins the 0.16.2 bridge release through this variable); when set it takes precedence. Defaults to null so the grouped variable applies."
  default     = null
}

variable "cluster_enabled_log_types" {
  description = "A list of the desired control plane logs to enable. For more information, see Amazon EKS Control Plane Logging documentation (https://docs.aws.amazon.com/eks/latest/userguide/control-plane-logs.html)"
  type        = list(string)
  default     = []
}

variable "cluster_version" {
  description = "Allows to set/change kubernetes cluster version, kubernetes version needs to be updated at leas once a year. Please check here for available versions https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html"
  type        = string
  default     = "1.35"
}

variable "cluster_addons" {
  description = "Cluster addon configurations to enable."
  type        = any
  default     = {}
}

variable "default_addons" {
  description = "Allows to set/override default eks addons(like coredns, kube-proxy, vpc-cni and eks-pod-identity-agent) configurations. Ww have them here to have this core components be managed via addons instead of default managed component. For coredns you can pass only the keys you want to override (e.g. replicaCount) and the rest will use module defaults."
  type = object({
    coredns = optional(object({
      most_recent          = optional(bool, true)
      configuration_values = optional(any, {}) # optional: pass only what you want to override (e.g. replicaCount = 3); defaults for replicaCount, resources, and corefile are applied when not set
    }), {})
    vpc-cni = optional(object({
      most_recent          = optional(bool, true)
      configuration_values = optional(any, {})
    }), {})
    kube-proxy = optional(object({
      most_recent          = optional(bool, true)
      configuration_values = optional(any, {})
    }), {})
    # Runs the agent DaemonSet that delivers credentials to pods through EKS Pod Identity
    # associations. Installed by default because Pod Identity is the preferred way to grant AWS
    # permissions to workloads in this module; without the agent an association is created but
    # never hands out credentials.
    eks-pod-identity-agent = optional(object({
      most_recent          = optional(bool, true)
      configuration_values = optional(any, {})
    }), {})
  })
  default = {}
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

variable "weave_scope_config" {
  description = "Weave scope namespace configuration variables"
  type = object({
    create_namespace        = bool
    namespace               = string
    annotations             = map(string)
    ingress_host            = string
    ingress_class           = string
    ingress_name            = string
    service_type            = string
    weave_helm_release_name = string
  })
  default = {
    create_namespace        = true
    namespace               = "meta-system"
    annotations             = {}
    ingress_host            = ""
    ingress_class           = ""
    service_type            = "NodePort"
    weave_helm_release_name = "weave"
    ingress_name            = "weave-ingress"
  }
}

variable "weave_scope_enabled" {
  description = "Weather enable Weave Scope or not"
  type        = bool
  default     = false
}

variable "bindings" {
  description = "Variable which describes group and role binding"
  type = list(object({
    group     = string
    namespace = string
    roles     = list(string)

  }))
  default = []
}

variable "roles" {
  description = "Variable describes which role will user have K8s"
  type = list(object({
    actions   = list(string)
    resources = list(string)
  }))
  default = []
}

variable "enable_sso_rbac" {
  description = "Enable SSO RBAC integration or not"
  type        = bool
  default     = false
}

variable "account_id" {
  type        = string
  default     = null
  description = "AWS Account Id to apply changes into"
}

variable "region" {
  type        = string
  default     = null
  description = "AWS Region name."
}

variable "vpc" {
  type = object({
    # for linking using existing vpc
    link = optional(object({
      id                 = string
      private_subnet_ids = list(string) # please have the existing vpc public/private subnets(at least 2 needed) tagged with corresponding tags(look into create case subnet tags defaults)
    }), { id = null, private_subnet_ids = null })
    # for creating new vpc
    create = optional(object({
      name                = string
      availability_zones  = list(string)
      cidr                = string
      private_subnets     = list(string)
      public_subnets      = list(string)
      public_subnet_tags  = optional(map(any), {}) # to pass additional tags for public subnet or override default ones. The default ones are: {"kubernetes.io/cluster/${var.cluster_name}" = "shared","kubernetes.io/role/elb" = 1}
      private_subnet_tags = optional(map(any), {}) # to pass additional tags for public subnet or override default ones. The default ones are: {"kubernetes.io/cluster/${var.cluster_name}" = "shared","kubernetes.io/role/internal-elb" = 1}
    }), { name = null, availability_zones = null, cidr = null, private_subnets = null, public_subnets = null })
  })

  # default     = {}
  description = "VPC configuration for eks, we support both cases create new vpc(create field) and using already created one(link)"

  validation {
    condition     = (try(var.vpc.link.id, null) != null || try(var.vpc.create.name, null) != null) && (try(var.vpc.link.id, null) == null || try(var.vpc.create.name, null) == null)
    error_message = "One of(just one, not both) vpc.link.* and vpc.create.* field list is must to set for vpc configuration"
  }
}

variable "metrics_exporter" {
  type        = string
  default     = "none" # before default was "adot", we disable by default `adot` as we are now using separate grafana stack setup module as k8s metric/log/trace collection tools
  description = "Metrics Exporter, can use `cloudwatch` or `adot`"
}

variable "nginx_ingress_controller_config" {
  type = object({
    enabled          = optional(bool, false)
    name             = optional(string, "nginx")
    create_namespace = optional(bool, true)
    namespace        = optional(string, "ingress-nginx")
    chart_version    = optional(string, "4.15.1")
    replicacount     = optional(number, 3)
    metrics_enabled  = optional(bool, true)
    configs          = optional(any, {}) # Configurations to pass and override default ones. Check the helm chart available configs here: https://artifacthub.io/packages/helm/ingress-nginx/ingress-nginx/4.15.1?modal=values
  })

  default = {
    enabled          = false
    name             = "nginx"
    create_namespace = true
    namespace        = "ingress-nginx"
    chart_version    = "4.15.1"
    replicacount     = 3
    metrics_enabled  = true
  }

  description = "Nginx ingress controller configs"
}

variable "adot_config" {
  description = "accept_namespace_regex defines the list of namespaces from which metrics will be exported, and additional_metrics defines additional metrics to export."
  type = object({
    accept_namespace_regex = optional(string, "(default|kube-system)")
    additional_metrics     = optional(list(string), [])
    log_group_name         = optional(string, "adot")
    log_retention          = optional(number, 14)
    helm_values            = optional(any, null)
    logging_enable         = optional(bool, false)
    resources = optional(object({
      limit = object({
        cpu    = optional(string, "200m")
        memory = optional(string, "200Mi")
      })
      requests = object({
        cpu    = optional(string, "200m")
        memory = optional(string, "200Mi")
      })
      }), {
      limit = {
        cpu    = "200m"
        memory = "200Mi"
      }
      requests = {
        cpu    = "200m"
        memory = "200Mi"
      }
    })
  })
  default = {
    accept_namespace_regex = "(default|kube-system)"
    additional_metrics     = []
    log_group_name         = "adot"
    log_retention          = 14
    logging_enable         = false
    helm_values            = null
    resources = {
      limit = {
        cpu    = "200m"
        memory = "200Mi"
      }
      requests = {
        cpu    = "200m"
        memory = "200Mi"
      }
    }
  }
}

variable "adot_version" {
  description = "The version of the AWS Distro for OpenTelemetry addon to use. If not passed it will get compatible version based on cluster_version"
  type        = string
  default     = null
}

variable "enable_kube_state_metrics" {
  type        = bool
  default     = null
  description = "Deprecated: use kube_state_metrics.enabled. Takes precedence when set."
}

variable "kube_state_metrics_chart_version" {
  type        = string
  default     = null
  description = "Deprecated: use kube_state_metrics.chart_version. Takes precedence when set."
}

// Cert manager: use cert_manager.resources, cert_manager.configs, cert_manager.namespace, cert_manager.atomic.
// TODO: create_cert_manager and cert_manager_chart_version remain in use for now; cert_manager.enabled and cert_manager.chart_version are reserved for future migration.
// If you want enable ADOT you should enable cert_manager (via create_cert_manager).
variable "create_cert_manager" {
  description = "If enabled it always gets deployed to the cert-manager namespace."
  type        = bool
  default     = false
}
variable "cert_manager_chart_version" {
  description = "The cert-manager helm chart version."
  type        = string
  default     = "1.20.0"
}

variable "cert_manager" {
  type = object({
    # enabled       = optional(bool, false)      # Reserved: will replace create_cert_manager when migrated, check above TODO for this
    # chart_version = optional(string, "1.20.0") # Reserved: will replace cert_manager_chart_version when migrated, check above TODO for this
    namespace = optional(string, "cert-manager") # Namespace where cert-manager is installed
    atomic    = optional(bool, true)             # Whether to auto rollback if helm install fails
    configs = optional(object({                  # default configuration (Helm values) passed to the cert-manager controller chart
      crds = optional(object({
        enabled = optional(bool, true) # Enable CRD installation
      }), {})
    }), {})
    extra_configs = optional(any, {}) # Extra configuration (Helm values) passed to the cert-manager controller chart
    resources = optional(object({     # Configuration for cert-manager resources (ClusterIssuers and Certificates)
      # Map of DNS01 secret data keyed by "${issuer.name}/${secret_ref.name}" (e.g. "letsencrypt-prod/cloudflare-api"). Pass sensitive token/API data here so for_each is not sensitive.
      dns01_secret_data = optional(map(map(string)), {})
      cluster_issuers = optional(list(object({
        name                    = optional(string, "letsencrypt-prod")                               # Name of the ClusterIssuer resource
        email                   = optional(string, "support@dasmeta.com")                            # Required - email for Let's Encrypt account registration
        server                  = optional(string, "https://acme-v02.api.letsencrypt.org/directory") # ACME server URL
        private_key_secret_name = optional(string, null)                                             # Optional: custom secret name for private key, defaults to cluster_issuer.name
        # DNS01 challenge solver. For Route53 in the same AWS account we create the IAM role for the cert-manager controller automatically (see iam_role below).
        # For other DNS providers (e.g. Cloudflare) or Route53 in another account: use secret_refs + dns01_secret_data to create API/token secrets here, or create them separately and reference in configs.
        dns01 = optional(object({
          enabled = optional(bool, false) # Enable DNS01 challenge solver
          configs = optional(any, {})     # DNS01 solver configuration (e.g., route53 configs, or secretRef for Cloudflare/other providers)
          # Optional: create Kubernetes secrets for the solver. List only names here; pass sensitive data via resources.dns01_secret_data so for_each is not sensitive. Created secret name = "${cluster_issuer.name}-${ref.name}".
          secret_refs = optional(list(object({
            name = string # Secret name (final name in cluster will be "${cluster_issuer.name}-${name}")
          })), [])
          iam_role = optional(object({
            enabled          = optional(bool, true)       # Enable IAM role for DNS01 (IRSA) - uses cert-manager service account from Helm chart
            hosted_zone_arns = optional(list(string), []) # Optional: restrict to specific hosted zones, empty list = all zones
          }), {})
        }), {})
        http01 = optional(object({
          enabled = optional(bool, false) # Enable HTTP01 challenge solver
          gateway_http_route = optional(object({
            parent_refs = optional(list(object({
              name      = string                                        # Gateway name
              namespace = optional(string, "istio-system")              # Gateway namespace
              kind      = optional(string, "Gateway")                   # Gateway kind
              group     = optional(string, "gateway.networking.k8s.io") # Gateway API group
            })), [])
          }), null) # Gateway API HTTP01 configuration
          ingress = optional(object({
            class = optional(string, "nginx") # Ingress class for HTTP01
          }), null)                           # Traditional Ingress HTTP01 configuration
        }), {})
      })), [])
      certificates = optional(list(object({
        name        = string                      # Certificate resource name
        namespace   = optional(string, "default") # Namespace for the certificate
        secret_name = optional(string, null)      # Optional: secret name for the issued cert; default is certificate name
        issuer_ref = object({
          name  = string                              # ClusterIssuer name to use
          kind  = optional(string, "ClusterIssuer")   # Issuer kind
          group = optional(string, "cert-manager.io") # Issuer API group
        })
        dns_names    = optional(list(string), []) # DNS names for the certificate
        common_name  = optional(string, null)     # Common name for the certificate
        duration     = optional(string, null)     # Certificate duration (e.g., "2160h" for 90 days)
        renew_before = optional(string, null)     # Renew before expiration (e.g., "360h" for 15 days)
        usages       = optional(list(string), []) # Certificate usages (e.g., ["server auth", "client auth"])
        configs      = optional(any, {})          # Extra configs to merge into the Certificate spec
      })), [])
    }), {})
  })
  default     = {}
  description = "Cert-manager configuration: resources (ClusterIssuers and Certificates), configs (extra Helm values), namespace, atomic. Supports DNS01 and HTTP01 challenge solvers."
}

variable "enable_efs_driver" {
  type        = bool
  default     = false
  description = "Weather install EFS driver or not in EKS"
}

variable "efs_storage_classes" {
  description = "Additional storage class configurations: by default, 2 storage classes are created - efs-sc and efs-sc-root which has 0 uid. One can add another storage classes besides these 2."
  type = list(object({
    name : string
    provisioning_mode : optional(string, "efs-ap")
    file_system_id : string
    directory_perms : optional(string, "755")
    base_path : optional(string, "/")
    uid : optional(number)
  }))
  default = []
}

variable "efs_id" {
  description = "EFS filesystem id in AWS"
  type        = string
  default     = null
}

variable "autoscaling" {
  description = "Weather enable cluster autoscaler for EKS, in case if karpenter enabled this config will be ignored and the cluster autoscaler will be considered as disabled"
  type        = bool
  default     = true
}

variable "autoscaler_image_patch" {
  type        = number
  description = "The patch number of autoscaler image"
  default     = 3
}

variable "scale_down_unneeded_time" {
  type        = number
  description = "Scale down unneeded in minutes"
  default     = 2
}

variable "enable_ebs_driver" {
  description = "Weather enable EBS-CSI driver or not"
  type        = bool
  default     = true
}

variable "ebs_csi_version" {
  description = "EBS CSI driver addon version, by default it will pick right version for this driver based on cluster_version"
  type        = string
  default     = null
}

variable "ebs_csi_storage_classes" {
  type = object({
    defaults = optional(object({                                        # defaults to pass StorageClass
      enabled                = optional(bool, true)                     # whether storage class enabled
      default                = optional(bool, false)                    # whether storage class is default
      storage_provisioner    = optional(string, "ebs.csi.aws.com")      # provisioner to use for storage class
      volume_binding_mode    = optional(string, "WaitForFirstConsumer") # when volume binding and dynamic provisioning should occur
      allow_volume_expansion = optional(bool, true)                     # whether the storage class allow volume expand
      reclaim_policy         = optional(string, "Retain")               # whether to "Retain" or "Delete" pv on pvc removal
      mount_options          = optional(list(string), [])               # mount options to set, for example ["file_mode=0700", "dir_mode=0777", "mfsymlinks", "uid=1000", "gid=1000", "nobrl", "cache=none"]
      parameters = optional(object({
        fsType    = optional(string, "ext4") # the filesystem of the volume
        encrypted = optional(string, "true") # whether to have storage encrypted
        kmsKeyId  = optional(string, null)   # the custom kms key to pass to encrypt storage when encrypted=true, by default aws managed key will be used
      }), {})
    }), {})
    extra_configs = optional(any, {}) # the map of {class-name}=>{class-configs} to customize predefined ones or create additional StorageClasses, the {class-configs} object has same field as var.storage_classes.defaults
  })
  default     = {}
  description = "The eks ebs-csi StorageClasses to create/configure. We have predefined StorageClasses: ebs-gp3, ebs-gp2, ebs-io2-3k, ebs-io2-5k, ebs-io2-8k, ebs-io2-16k, ebs-io2-32k, ebs-io2-64k, ebs-st1 and ebs-sc1. This ones can be customized or extended with additional ones by using var.storage_classes.extra_configs"
}

variable "s3_csi" {
  type = object({
    enabled       = optional(bool, false)
    addon_version = optional(string, null)     # if not passed it will use latest compatible version
    buckets       = optional(list(string), []) # the name of buckets to create policy to be able to mount them to containers, if not specified it uses all/*
    configs = optional(object({                # allows to pass additional addon configs to override default ones
      node = optional(object({
        tolerateAllTaints = optional(bool, true) # Whether mountpoint for S3 CSI Driver Pods will tolerate all taints and will be scheduled in all nodes
      }), {})
    }), {})
  })
  default     = {}
  description = "S3 CSI driver addon version, by default it will pick right version for this driver based on cluster_version"
}

variable "autoscaler_limits" {
  type = object({
    cpu    = string
    memory = string
  })
  default = {
    cpu    = "100m"
    memory = "600Mi"
  }
}

variable "autoscaler_requests" {
  type = object({
    cpu    = string
    memory = string
  })
  default = {
    cpu    = "100m"
    memory = "600Mi"
  }
}

variable "enable_api_gw_controller" {
  description = "Weather enable API-GW controller or not"
  type        = bool
  default     = false
}

variable "api_gw_deploy_region" {
  description = "Region in which API gatewat will be configured"
  type        = string
  default     = ""
}

variable "api_gateway_resources" {
  description = "Nested map containing API, Stage, and VPC Link resources"
  default     = []
  type = list(object({
    namespace = string
    api = object({
      name         = string
      protocolType = string
    })
    stages = optional(list(object({
      name        = string
      namespace   = string
      apiRef_name = string
      stageName   = string
      autoDeploy  = bool
      description = string
    })))
    vpc_links = optional(list(object({
      name      = string
      namespace = string
    })))
  }))
}
variable "enable_node_problem_detector" {
  type    = bool
  default = true
}

variable "enable_olm" {
  type        = bool
  default     = false
  description = "To install OLM controller (experimental)."
}

variable "prometheus_metrics" {
  description = "Prometheus Metrics"
  type        = any
  default     = []
}

variable "enable_portainer" {
  description = "Enable Portainer provisioning or not"
  type        = bool
  default     = false
}

variable "portainer_config" {
  description = "Portainer hostname and ingress config."
  type = object({
    host           = optional(string, "portainer.dasmeta.com")
    enable_ingress = optional(bool, true)
  })
  default = {}
}

variable "alarms" {
  type = object({
    enabled       = optional(bool, false) # we need to have cloudwatch metrics based alarms disabled by default, as we disabled adot/cloudwatch metric exporters by default.
    sns_topic     = optional(string, "")
    custom_values = optional(any, {})
  })
  default     = {}
  description = "Creates cloudwatch alarms  on ContainerInsights `cluster_failed_node_count` metric. If one of adot/cloudwatch metrics_exporters is not enabled then we have to disable alarms as specified metric do not exist and creation may fail. You need set sns topic name if you enable alarms. For customize alarms threshold use custom_values"
}

variable "additional_priority_classes" {
  type = list(object({
    name  = string
    value = string # number in string form
  }))
  description = "Defines Priority Classes in Kubernetes, used to assign different levels of priority to pods. By default, this module creates three Priority Classes: 'high'(1000000), 'medium'(500000) and 'low'(250000) . You can also provide a custom list of Priority Classes if needed."
  default     = []
}

variable "external_dns" {
  type = object({
    enabled = optional(bool, false)
    configs = optional(any, {})
  })
  default = {
    enabled = false
  }
  description = "Allows to install external-dns helm chart and related roles, which allows to automatically create R53 records based on ingress/service domain/host configs"
}

variable "flagger" {
  type = object({
    enabled                    = optional(bool, false)
    namespace                  = optional(string, "ingress-nginx") # The flagger operator helm being installed on same namespace as mesh/ingress provider so this field need to be set based on which ingress/mesh we are going to use, more info in https://artifacthub.io/packages/helm/flagger/flagger
    configs                    = optional(any, {})                 # Available options can be found in https://artifacthub.io/packages/helm/flagger/flagger
    metrics_and_alerts_configs = optional(any, {})                 # Available options can be found in https://github.com/dasmeta/helm/tree/flagger-metrics-and-alerts-0.1.0/charts/flagger-metrics-and-alerts
    enable_loadtester          = optional(bool, false)             # Whether to install flagger loadtester helm
  })
  default = {
    enabled = false
  }
  description = "Allows to create/deploy flagger operator to have custom rollout strategies like canary/blue-green and also it allows to create custom flagger metric templates"
}

variable "nvidia_gpu_driver" {
  type = object({
    enabled          = optional(bool, false)
    namespace        = optional(string, "kube-system")
    create_namespace = optional(bool, false)
    configs = optional(any, {
      nodeSelector = {
        nodetype = "gpu"
      }

      tolerations = [
        {
          effect   = "NoSchedule"
          key      = "nodetype"
          operator = "Equal"
          value    = "gpu"
        }
      ]

      affinity = null # empty affinity
    })
  })
  default     = {}
  description = "Configuration block for enabling and customizing the NVIDIA GPU driver installation."
}

variable "karpenter" {
  type = object({
    enabled          = optional(bool, true)
    configs          = optional(any, {})                               # karpenter chart configs, merged on top of module defaults (replicas=2, priorityClassName=system-cluster-critical). Lowering replicas to 1 leaves the controller with no failover during any restart; see modules/karpenter/variables.tf. Options: https://github.com/aws/karpenter-provider-aws/blob/v1.14.1/charts/karpenter/values.yaml
    resource_configs = optional(any, { nodePools = { general = {} } }) # karpenter resources creation configs, available options can be fount here: https://github.com/dasmeta/helm/tree/karpenter-resources-0.1.0/charts/karpenter-resources
    # IMPORTANT, for any nodePool that should NOT be replaced when AWS publishes a new EKS AMI: set
    # template.spec.nodeClassRef.name = "on-demand". Requiring the on-demand CAPACITY TYPE does not protect
    # a pool, and neither does naming the pool "on-demand" -- the node class is selected by nodeClassRef.name
    # alone. Without it the pool follows al2023@latest and drifts on every AMI release. See the callout at
    # the top of docs/eks-stability-guide.md.
    resource_configs_defaults = optional(any, {})   # the default used for karpenter node pool creation, the available values to override/set can be found in karpenter submodule corresponding variable modules/karpenter/values.tf
    controller_resources      = optional(any, null) # resources for the karpenter controller container; defaults to requests 250m/512Mi with a 1Gi memory limit and deliberately no cpu limit, see modules/karpenter/variables.tf
  })
  default = {
    enabled = true
  }

  # Terraform object type conversion SILENTLY DROPS attributes the target type does not declare. The submodule
  # types resource_configs_defaults as an object with only `default` and `gpu`, so anything placed at the top
  # level is discarded on the way in and the module falls back to its own defaults -- with no error at plan or
  # apply. Two examples in this repository carried `limits` at the top level and had been silently running the
  # default cpu ceiling of 1000 instead of the 11 they asked for. This validation turns that into a loud failure.
  validation {
    condition = alltrue([
      for key in keys(try(var.karpenter.resource_configs_defaults, {})) : contains(["default", "gpu", "on-demand"], key)
    ])
    error_message = "karpenter.resource_configs_defaults accepts only the keys `default`, `gpu` and `on-demand`. Any other key is silently dropped by terraform and never takes effect. Nest your settings, e.g. resource_configs_defaults = { default = { limits = { cpu = 11 } } }."
  }

  description = <<-EOT
    Allows to create/deploy/configure karpenter operator and its resources to have custom node auto-scaling.

    Defaults include replicas=2, priorityClassName=system-cluster-critical, Balanced consolidation with a 15m
    settle time, declarative AMI selection via alias, and a 06:00-18:00 UTC Mon-Fri window during which
    voluntary consolidation is suppressed. Disruption windows are evaluated in UTC only and should be
    overridden for setups outside central Europe.
  EOT
}

variable "keda" {
  type = object({
    enabled          = optional(bool, true)
    name             = optional(string, "keda")   # keda chart name,
    namespace        = optional(string, "keda")   # keda chart namespace
    create_namespace = optional(bool, true)       # create keda chart
    keda_version     = optional(string, "2.20.0") # chart version
    attach_policies = optional(object({
      sqs = bool
    }), { sqs = false })
    keda_trigger_auth_additional = optional(any, null)
  })
  default = {
    enabled          = true
    name             = "keda"
    namespace        = "keda"
    create_namespace = true
    keda_version     = "2.20.0"
  }
  description = "Allows to create/deploy/configure keda"
}

variable "namespaces_and_docker_auth" {
  type = object({
    enabled = optional(bool, false)
    list    = optional(list(string), []) # list of application namespaces to create/init with cluster creation
    labels  = optional(any, {})          # map of key=>value strings to attach to namespaces
    dockerAuth = optional(object({       # docker hub image registry configs, this based external secrets operator(operator should be enabled). which will allow to create 'kubernetes.io/dockerconfigjson' type secrets in app(and also all other) namespaces and configure app namespaces to use this
      enabled                 = optional(bool, false)
      refreshTime             = optional(string, "3m")                                         # frequency to check filtered namespaces and create ExternalSecrets (and k8s secret)
      refreshInterval         = optional(string, "1h")                                         # frequency to pull/refresh data from aws secret
      name                    = optional(string, "docker-registry-auth")                       # the name to use when creating k8s resources
      secretManagerSecretName = optional(string, "account")                                    # aws secret manager secret name where dockerhub credentials placed, we use "account" default secret
      namespaceSelector       = optional(any, { matchLabels : { "docker-auth" = "enabled" } }) # namespaces selector expression, the app namespaces created here will have this selectors by default, but for other namespaces you may need to set labels manually. this can be set to empty object {} to create secrets in all namespaces
      registries = optional(list(object({                                                      # docker registry configs
        url         = optional(string, "https://index.docker.io/v1/")                          # docker registry server url
        usernameKey = optional(string, "DOCKER_HUB_USERNAME")                                  # the aws secret manager secret key where docker registry username placed
        passwordKey = optional(string, "DOCKER_HUB_PASSWORD")                                  # the aws secret manager secret key where docker registry password placed, NOTE: for dockerhub under this key should be set personal access token instead of standard ui/profile password
        authKey     = optional(string)                                                         # the aws secret manager secret key where docker registry auth placed
      })), [{ url = "https://index.docker.io/v1/", usernameKey = "DOCKER_HUB_USERNAME", passwordKey = "DOCKER_HUB_PASSWORD", authKey = null }])
    }), { enabled = false })
  })
  default     = {}
  description = "Allows to create application namespaces, like 'prod' or 'dev' automatically. it can also set to use docker hub credential for image pull"
}

variable "linkerd" {
  type = object({
    enabled                     = optional(bool, true)
    chart_repository            = optional(string, "https://helm.linkerd.io/edge") # Linkerd Helm repository to use for CRDs, control plane, and viz charts
    crds_chart_version          = optional(string, "2025.10.7")                    # linkerd-crds chart version
    chart_version               = optional(string, "2025.10.7")                    # linkerd-control-plane chart version
    viz_chart_version           = optional(string, "2025.10.7")                    # linkerd-viz chart version
    configs                     = optional(any, {})                                # allows to override default configs of linkerd main helm chart, check underlying sub-module module for more info
    configs_crds                = optional(any, {})                                # allows to override default configs of the linkerd-crds helm chart, the module defaults installGatewayAPI to true; set it to false where another component already owns the Gateway API CRDs
    configs_viz                 = optional(any, {})                                # allows to override default configs of linkerd viz helm chart, check underlying sub-module module for more info
    prometheus_cadvisor_enabled = optional(bool, true)                             # collect cluster-wide container metrics in Viz Prometheus; disable when another collector provides them
    crds_create                 = optional(bool, true)                             # whether to have linkerd crd installed
    viz_create                  = optional(bool, true)                             # whether to have linkerd monitoring/dashboard tooling installed
  })
  default = {
    enabled            = true
    chart_repository   = "https://helm.linkerd.io/edge"
    crds_chart_version = "2025.10.7"
    chart_version      = "2025.10.7"
    viz_chart_version  = "2025.10.7"
  }
  description = "Allows to create/configure linkerd in eks cluster"
}

variable "istio" {
  type = object({
    enabled = optional(bool, false)
    configs = optional(any, {}) # Istio configuration, see terraform-any-shared/modules/istio for available options
  })
  default     = {}
  description = "Allows to create/configure Istio with Gateway API in eks cluster. NOTE: IAM role is typically NOT needed - AWS Load Balancer Controller (which has its own IAM role) handles LoadBalancer creation for all LoadBalancer services, including those created by istio-gateway Helm chart and Gateway API Gateways."
}

variable "event_exporter" {
  type = object({
    enabled = optional(bool, false)
    configs = optional(any, {})
  })
  default = {
    enabled = false
    ## example of configs
    # configs = {
    #   config = {
    #     receivers = [
    #       {
    #         name = "webhook-prod"
    #         webhook = {
    #           endpoint = "https://n8n.dasmeta.com/webhook/<n8n-webhook-trigger-id>?accountId=<accountId-in-cloudbrowser>" # not a real one
    #         }
    #       }
    #     ]
    #     route = {
    #       routes = [
    #         {
    #           match = [{ receiver : "webhook-prod" }]
    #         }
    #       ]
    #     }
    #   }
    # }
  }
  description = "Allows to create/configure event_exporter in eks cluster. The configs option is object to pass corresponding to preferred helm values.yaml, for more details check: https://artifacthub.io/packages/helm/bitnami/kubernetes-event-exporter?modal=values"
}

variable "node_local_dns" {
  type = object({
    enabled = optional(bool, false) # TODO: in case having local-dns enabled is common case consider having it enabled by default, for now only high load having setups may need to enable local-dns caching
    configs = optional(any, {})
  })
  default     = {}
  description = "Allows to enable/install the NodeLocal DNSCache, to improves Cluster DNS performance"
}

variable "kyverno" {
  type = object({
    # Default OFF since 3.0.0. kyverno registers admission webhooks with failurePolicy=Fail, which means the
    # API calls they match are REJECTED whenever no healthy backend exists rather than being skipped -- so an
    # admission controller with too few replicas is a cluster-wide veto held by a single pod. It was enabled
    # by default only to carry the temporary `bitnami-to-bitnamilegacy` image rewrite, which is a workaround,
    # not a permanent policy engine requirement. Pin the registry in the workload's own image config instead;
    # assessment section E8 lists any image still pointing at `bitnami`. Enable this only where the cluster
    # genuinely uses policy enforcement, and give the admission controller 2+ replicas when you do.
    enabled         = optional(bool, false)
    policies        = optional(list(string), ["bitnami-to-bitnamilegacy"]) # Predefined kyverno rules to apply/enable. supported rule are "bitnami-to-bitnamilegacy"
    custom_policies = optional(any, [])                                    # Custom kyverno rules to apply. The custom policies are list of objects. check for more details in terraform module "dasmeta/shared/any//modules/kyverno"
    extra_configs   = optional(any, {})                                    # Configs to pass and override kyverno helm values.yaml defaults and var.default_configs if needed more fine control. for more info check https://artifacthub.io/packages/helm/kyverno/kyverno?modal=values
  })
  default     = {}
  description = "Allows to enable/install the kyverno k8s policies management tool/operator. Disabled by default since 3.0.0: it carries a cluster-wide admission webhook with failurePolicy=Fail, and the predefined \"bitnami-to-bitnamilegacy\" policy it shipped for was a temporary migration aid. Pin the registry in each workload image instead -- eks-assess.sh section E8 lists any that still need it."
}

variable "tags" {
  description = "Extra tags to attach to eks cluster."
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
    groups once (see the 3.4.0 upgrade note). When enabled, every managed node group that builds its own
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

variable "metrics_server" {
  type = object({
    enabled       = optional(bool, true)               # Install metrics-server when the cluster is created.
    name          = optional(string, "metrics-server") # Helm release name; an empty string uses the cluster name as a prefix.
    chart_version = optional(string, "7.4.12")         # Helm chart version.
    configs = optional(object({                        # Common chart settings; omitted fields use the pinned chart defaults.
      replicas              = optional(number)         # Full replicas; the chart defaults to one.
      resources             = optional(any)            # Per-replica Kubernetes resource requests and limits.
      affinity              = optional(any)            # Kubernetes affinity rules.
      pod_disruption_budget = optional(any)            # Chart disruption-budget configuration.
    }), {})
    extra_configs = optional(any, {}) # Additional chart values, deep-merged after configs.
  })
  default     = {}
  nullable    = false
  description = "Settings for the metrics-server release installed with the EKS cluster."

  validation {
    condition     = var.metrics_server.configs.replicas == null ? true : (var.metrics_server.configs.replicas >= 1 && floor(var.metrics_server.configs.replicas) == var.metrics_server.configs.replicas)
    error_message = "configs.replicas must be a positive whole number when provided."
  }
}

variable "kube_state_metrics" {
  type = object({
    enabled       = optional(bool, false)                  # Install kube-state-metrics.
    name          = optional(string, "kube-state-metrics") # Helm release name.
    chart_version = optional(string, "7.8.1")              # Helm chart version.
    configs = optional(object({                            # Common chart settings; omitted fields use the pinned chart defaults.
      replicas              = optional(number)             # Full replicas; the chart defaults to one.
      resources             = optional(any)                # Per-replica Kubernetes resource requests and limits.
      affinity              = optional(any)                # Kubernetes affinity rules.
      pod_disruption_budget = optional(any)                # Chart disruption-budget configuration.
    }), {})
    extra_configs = optional(any, {}) # Additional chart values, deep-merged after configs.
  })
  default     = {}
  nullable    = false
  description = "Settings for the optional kube-state-metrics release."

  validation {
    condition     = var.kube_state_metrics.configs.replicas == null ? true : (var.kube_state_metrics.configs.replicas >= 1 && floor(var.kube_state_metrics.configs.replicas) == var.kube_state_metrics.configs.replicas)
    error_message = "configs.replicas must be a positive whole number when provided."
  }
}
