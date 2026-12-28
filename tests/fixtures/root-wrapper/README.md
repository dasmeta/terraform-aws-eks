# root-wrapper

<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.3.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_this"></a> [this](#module\_this) | ../../.. | n/a |

## Resources

| Name | Type |
|------|------|
| [aws_kms_key.external](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_cluster_name"></a> [cluster\_name](#input\_cluster\_name) | n/a | `string` | n/a | yes |
| <a name="input_cluster_version"></a> [cluster\_version](#input\_cluster\_version) | n/a | `string` | n/a | yes |
| <a name="input_karpenter"></a> [karpenter](#input\_karpenter) | n/a | `any` | n/a | yes |
| <a name="input_node_groups"></a> [node\_groups](#input\_node\_groups) | n/a | `any` | n/a | yes |
| <a name="input_node_groups_default"></a> [node\_groups\_default](#input\_node\_groups\_default) | n/a | `any` | <pre>{<br/>  "ami_type": "AL2023_x86_64_STANDARD",<br/>  "capacity_type": "ON_DEMAND",<br/>  "disk_size": 50,<br/>  "iam_role_additional_policies": {<br/>    "CloudWatchAgentServerPolicy": "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"<br/>  },<br/>  "instance_types": [<br/>    "t3.medium",<br/>    "t3a.medium"<br/>  ]<br/>}</pre> | no |
| <a name="input_node_groups_root_volume"></a> [node\_groups\_root\_volume](#input\_node\_groups\_root\_volume) | n/a | `any` | `{}` | no |
| <a name="input_use_apply_time_kms_key_arn"></a> [use\_apply\_time\_kms\_key\_arn](#input\_use\_apply\_time\_kms\_key\_arn) | When true, node\_groups\_root\_volume.kms\_key.arn is replaced by the ARN of a key created here, which a plan cannot know: it proves key creation never depends on the ARN value. | `bool` | `false` | no |
| <a name="input_vpc"></a> [vpc](#input\_vpc) | n/a | `any` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_node_root_volume_kms_key_arn"></a> [node\_root\_volume\_kms\_key\_arn](#output\_node\_root\_volume\_kms\_key\_arn) | n/a |
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
