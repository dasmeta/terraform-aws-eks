# root-wrapper

<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.3.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_this"></a> [this](#module\_this) | ../../.. | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_cluster_name"></a> [cluster\_name](#input\_cluster\_name) | n/a | `string` | n/a | yes |
| <a name="input_cluster_version"></a> [cluster\_version](#input\_cluster\_version) | n/a | `string` | n/a | yes |
| <a name="input_karpenter"></a> [karpenter](#input\_karpenter) | n/a | `any` | n/a | yes |
| <a name="input_node_groups"></a> [node\_groups](#input\_node\_groups) | n/a | `any` | n/a | yes |
| <a name="input_node_groups_default"></a> [node\_groups\_default](#input\_node\_groups\_default) | n/a | `any` | <pre>{<br/>  "ami_type": "AL2023_x86_64_STANDARD",<br/>  "capacity_type": "ON_DEMAND",<br/>  "instance_types": [<br/>    "t3.medium",<br/>    "t3a.medium"<br/>  ]<br/>}</pre> | no |
| <a name="input_node_groups_root_volume"></a> [node\_groups\_root\_volume](#input\_node\_groups\_root\_volume) | n/a | `any` | `{}` | no |
| <a name="input_vpc"></a> [vpc](#input\_vpc) | n/a | `any` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_node_root_volume_kms_key_arn"></a> [node\_root\_volume\_kms\_key\_arn](#output\_node\_root\_volume\_kms\_key\_arn) | n/a |
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
