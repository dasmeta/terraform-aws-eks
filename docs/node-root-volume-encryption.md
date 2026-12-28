# Encrypting EKS managed node group root volumes

For the delivery team, enabling `node_groups_root_volume` on clusters built on `dasmeta/eks/aws`.
Ticket: RDGA-8621. Module release: **3.3.0** (opt-in; adopting the version changes nothing).

## Why

The upstream node group module ignores `disk_size` when it builds its own launch template, which is the
default (`use_custom_launch_template = true`). Those managed node group nodes therefore run on the AMI default
root volume: **20 GiB, unencrypted**. Security scanners report it as `ec2_ebs_volume_encryption`. Karpenter
nodes and the EBS CSI storage classes are already encrypted and are not affected.

## What enabling it does

```hcl
node_groups_root_volume = {
  enabled = true
  # volume_size = 50, volume_type = "gp3", device_name = "/dev/xvda", encrypted = true (defaults)
  # kms_key = { create = false, arn = "arn:aws:kms:..." }  # to use an existing key instead
}
```

- **Which groups:** every managed node group that is created, builds its own launch template, and has no
  `block_device_mappings` on the group or in `node_groups_default`. Groups with their own mapping keep it.
  Groups with `use_custom_launch_template = false` keep using `disk_size` (default 50) and are not encrypted
  by this setting; for those, rely on account-level EBS encryption by default (`dasmeta/account/aws`
  `ebs_encryption_by_default`).
- **Key:** with `kms_key.create = true` (default) the module creates a customer managed key,
  `alias/eks/<cluster>/node-root-volume`, with yearly rotation. Its policy gives the account root full
  administration and lets any principal in the account use the key **only through EC2**
  (`kms:ViaService = ec2.<region>.amazonaws.com`, `kms:CallerAccount = <account>`), the same shape as the AWS
  managed `aws/ebs` key. That covers the EC2 Auto Scaling service-linked role without naming it, so the
  policy is valid even before `AWSServiceRoleForAutoScaling` exists. No key is created when no group uses the
  mapping.
- **Existing key:** with `kms_key = { create = false, arn = ... }` the key policy is yours. It must let the
  EC2 Auto Scaling service-linked role (or EC2 on the account's behalf, as above) use the key and create
  grants, or node launches fail with `Client.InvalidKMSKey.InvalidState`. The ARN may be known only at apply.

## Expected plan

Per affected managed node group:

| Resource | Action |
|---|---|
| `aws_kms_key.node_root_volume[0]` and `aws_kms_alias.node_root_volume[0]` | create (once per cluster, unless `kms_key.create = false`) |
| `module.eks_managed_node_group["<name>"].aws_launch_template.this[0]` | update in place: new version with `block_device_mappings` `/dev/xvda`, gp3, 50 GiB, `encrypted = true`, `kms_key_id = <key>` |
| `module.eks_managed_node_group["<name>"].aws_eks_node_group.this[0]` | update in place: `launch_template.version` |

Nothing else may change. Stop if the plan replaces a node group, changes the cluster, or touches karpenter.

## Rollout

1. Pick a quiet period. The managed node groups usually run karpenter, CoreDNS and other critical add-ons.
2. Check the PodDisruptionBudgets on those add-ons allow one pod to move at a time, and the group has room to
   surge (`update_config`, `max_size`).
3. Enable on a non-production cluster first, then production.
4. Apply. EKS replaces the nodes with surge and drains them within PodDisruptionBudgets, as for an AMI update
   (allow about 15 minutes per group).
5. Verify:
   ```bash
   aws ec2 describe-volumes --filters Name=tag:eks:cluster-name,Values=<cluster> Name=attachment.device,Values=/dev/xvda \
     --query 'Volumes[].[VolumeId,Encrypted,KmsKeyId,Size,VolumeType]' --output table
   kubectl get nodes -l eks.amazonaws.com/nodegroup
   ```
   Every root volume shows `True`, the new key, 50 and gp3; every node is `Ready`.

## Rollback

- **During the roll** (nodes fail to join, usually a key policy problem): set `enabled = false` and apply.
  The launch template goes back to the previous shape and EKS rolls the group again onto unencrypted
  AMI-default volumes. Check the key policy before trying again.
- **After the roll:** the same. When the module created the key, removing it **schedules its deletion**
  (`deletion_window_in_days`, default 30) instead of deleting it. The roll back completes well inside that
  window and the encrypted root volumes are deleted with their nodes (`delete_on_termination = true`).
  If you need the key back, cancel the deletion before the window ends:
  ```bash
  aws kms cancel-key-deletion --key-id <key-id> && aws kms enable-key --key-id <key-id>
  ```
  then import it into state again.
- **Never** delete or disable the key while any node still runs on a volume it encrypts: those nodes stop
  being able to read their root volume on the next restart.

## Changing the key later

Switching between the module key and an existing key, or changing `volume_size` or `volume_type`, creates a
new launch template version and rolls the groups again. Apply it like the first rollout.
