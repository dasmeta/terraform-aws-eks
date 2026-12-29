# Encrypting EKS managed node group root volumes

For the delivery team, enabling `node_groups_root_volume` on clusters built on `dasmeta/eks/aws`.
Ticket: RDGA-8621. Module release: **3.4.0** (opt-in; adopting the version changes nothing).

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
  administration. Key use is limited to the EC2 Auto Scaling service-linked role, the identity that launches
  managed node group instances, and only through EC2 in this account (`aws:PrincipalArn`,
  `kms:ViaService = ec2.<region>.amazonaws.com`, `kms:CallerAccount`); grants only for AWS resources
  (`kms:GrantIsForAWSResource`). The role is matched by condition rather than named as the principal, so the
  policy is valid even before `AWSServiceRoleForAutoScaling` exists. Other identities (backup, snapshot
  copies, manual volume work) need their own statement: use an existing key with its own policy for that.
  No key is created when no group uses the mapping.
- **Existing key:** with `kms_key = { create = false, arn = ... }` the key policy is yours. It must let the
  EC2 Auto Scaling service-linked role use the key through EC2 and create grants for AWS resources, or node
  launches fail with `Client.InvalidKMSKey.InvalidState`. The ARN may be known only at apply.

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
5. Verify from the nodes themselves rather than by volume tags (the root volumes do not carry an
   `eks:cluster-name` tag):
   ```bash
   ids=$(kubectl get nodes -l eks.amazonaws.com/nodegroup -o jsonpath='{range .items[*]}{.spec.providerID}{"\n"}{end}' | awk -F/ '{print $NF}')
   [ -n "$ids" ] || { echo "no managed node group nodes found: check the kube context and label" >&2; exit 1; }
   vols=$(aws ec2 describe-instances --instance-ids $ids \
     --query 'Reservations[].Instances[].BlockDeviceMappings[?DeviceName==`/dev/xvda`].Ebs.VolumeId[]' --output text)
   [ -n "$vols" ] || { echo "no /dev/xvda root volumes found for $ids" >&2; exit 1; }
   aws ec2 describe-volumes --volume-ids $vols \
     --query 'Volumes[].[VolumeId,Encrypted,KmsKeyId,Size,VolumeType]' --output table
   ```
   There is one row per node. Every row shows `True`, the new key, 50 and gp3, and every node is `Ready`.

## Rollback

**Scheduling deletion disables the key at once.** The 30-day window (`deletion_window_in_days`) only lets you
cancel the deletion: from the moment it is scheduled, KMS refuses every cryptographic operation with the key.
A node that still runs on a volume encrypted with it keeps running, but cannot be started again after a stop,
and no volume can be created from its snapshots. With the module key, setting `enabled = false` (or switching
to another key) would schedule that deletion **in the same apply** that starts rolling the nodes. So take the
key out of Terraform's hands first, roll back, and delete it only when nothing depends on it:

> **Existing keys are out of scope.** Steps 1, 3 and 4 apply only to the key **this module created**
> (`kms_key.create = true`, alias `alias/eks/<cluster>/node-root-volume`). A key passed with
> `kms_key = { create = false, arn = ... }` is not managed by this module and is never destroyed by it, and it
> may encrypt other volumes, snapshots or services. Do not remove it from state, delete its alias or schedule
> its deletion as part of this rollback. Only step 2 applies, and the key stays as it is. Before running
> step 4, confirm the key is the module's own: `aws kms list-aliases --key-id <key-arn>` must show
> `alias/eks/<cluster>/node-root-volume`, and its description must name this cluster.

1. Keep the key: remove it and its alias from state, so the next apply does not destroy them (the key stays
   enabled in AWS):
   ```bash
   terraform state rm 'module.<eks>.module.eks-cluster[0].aws_kms_alias.node_root_volume[0]' \
                      'module.<eks>.module.eks-cluster[0].aws_kms_key.node_root_volume[0]'
   ```
2. Set `node_groups_root_volume = { enabled = false }` and apply. The plan must show the launch template and
   node group updates and **no** KMS destroy. EKS rolls the groups onto AMI-default volumes.
3. Wait until nothing uses the key. Each of these must return nothing:
   ```bash
   aws ec2 describe-volumes   --filters Name=kms-key-id,Values=<key-arn> --query 'Volumes[].VolumeId'
   aws ec2 describe-snapshots --owner-ids self --filters Name=kms-key-id,Values=<key-arn> --query 'Snapshots[].SnapshotId'
   aws ec2 describe-images    --owners self --query 'Images[?BlockDeviceMappings[?Ebs.KmsKeyId==`<key-arn>`]].ImageId'
   ```
   Also check that no launch template version still in use references the key.
4. Only then delete the alias and schedule the key's deletion:
   ```bash
   aws kms delete-alias --alias-name alias/eks/<cluster>/node-root-volume
   aws kms schedule-key-deletion --key-id <key-arn> --pending-window-in-days 30
   ```
   If something turns out to depend on it, `aws kms cancel-key-deletion --key-id <key-arn>` followed by
   `aws kms enable-key --key-id <key-arn>` restores it within the window.

To roll back while nodes fail to join: with an existing key (usually a key policy problem), only step 2
applies. With the module key, follow all steps; step 1 is still needed, because any nodes that did launch
are using it.

## Changing the key later

Switching between the module key and an existing key, or changing `volume_size` or `volume_type`, creates a
new launch template version and rolls the groups again. Moving away from the module key also destroys it in
the same apply, so follow steps 1, 3 and 4 of [Rollback](#rollback) around that apply.
