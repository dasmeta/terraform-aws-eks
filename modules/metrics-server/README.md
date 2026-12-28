<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
# Installs metrics-server helm chart

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_helm"></a> [helm](#requirement\_helm) | >= 2.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_helm"></a> [helm](#provider\_helm) | >= 2.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [helm_release.metrics_server](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/resources/release) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_chart_version"></a> [chart\_version](#input\_chart\_version) | The app chart version | `string` | `"7.4.12"` | no |
| <a name="input_configs"></a> [configs](#input\_configs) | Optional HA settings; omitted fields preserve the owned chart defaults. | <pre>object({<br/>    replicas              = optional(number) # Full replicas; omitted keeps the chart default.<br/>    resources             = optional(any)    # Per-replica Kubernetes resource requests and limits.<br/>    affinity              = optional(any)    # Kubernetes affinity, including host separation.<br/>    pod_disruption_budget = optional(any)    # Chart disruption-budget configuration.<br/>  })</pre> | `{}` | no |
| <a name="input_extra_configs"></a> [extra\_configs](#input\_extra\_configs) | Additional chart values, applied after configs. | `any` | `{}` | no |
| <a name="input_name"></a> [name](#input\_name) | Metrics server name. | `string` | `"metrics-server"` | no |

## Outputs

No outputs.
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
