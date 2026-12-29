#!/usr/bin/env python3
"""Asserts the planned launch templates, node groups and KMS resources of every run in
tests/node_root_volume.tftest.hcl.

terraform test assertions cannot reach resources inside nested modules, and the launch template a managed
node group gets is built by the upstream node group module. `terraform test -json -verbose` emits each run's
full plan, so this script reads it and checks what would actually be created.

Usage: tests/node-root-volume/check.py <file with `terraform test -json -verbose` output>
"""
import json
import sys

EKS = 'module.this.module.eks-cluster[0]'
NG = EKS + '.module.eks-cluster.module.eks_managed_node_group["{}"]'
KEY = EKS + '.aws_kms_key.node_root_volume[0]'
ALIAS = EKS + '.aws_kms_alias.node_root_volume[0]'
MOCK_KEY = 'arn:aws:kms:eu-central-1:111111111111:key/00000000-0000-0000-0000-00000000c0de'
GIVEN_KEY = 'arn:aws:kms:eu-central-1:111111111111:key/11111111-2222-3333-4444-555555555555'


def module_mapping(kms_key_id, encrypted='true'):
    return {'device_name': '/dev/xvda', 'volume_size': 50, 'volume_type': 'gp3',
            'encrypted': encrypted, 'kms_key_id': kms_key_id, 'delete_on_termination': 'true'}


def consumer_mapping(size):
    return {'device_name': '/dev/xvda', 'volume_size': size, 'volume_type': 'gp3',
            'encrypted': 'true', 'kms_key_id': None}


# Per run: the expected root mapping of each group's launch template ([] = none, 'unknown' = known only at
# apply, 'no-lt' = EKS builds the template, so the group must carry disk_size = 50), and whether the
# module's key is created.
EXPECT = {
    'default_is_opt_in': ({'default': []}, False),
    'null_input_uses_defaults': ({'default': []}, False),
    'enabled_creates_module_key': ({'default': module_mapping(MOCK_KEY)}, True),
    'existing_key_is_used_as_given': ({'default': module_mapping(GIVEN_KEY)}, False),
    'apply_time_key_arn_still_plans': ({'default': 'unknown'}, False),
    'apply_time_arn_in_group_mapping_still_plans': ({'default': module_mapping(GIVEN_KEY), 'custom': 'unknown'}, False),
    'apply_time_arn_in_default_mapping_still_plans': ({'default': 'unknown'}, False),
    'null_node_groups_default_still_plans': ({'default': module_mapping(GIVEN_KEY)}, False),
    'unencrypted_uses_no_key': ({'default': module_mapping(None, encrypted='false')}, False),
    'no_managed_groups_creates_no_key': ({}, False),
    'default_mapping_override_wins': ({'default': consumer_mapping(30)}, False),
    'group_mapping_override_wins': ({'default': module_mapping(GIVEN_KEY), 'custom': consumer_mapping(80)}, False),
    'only_overridden_groups_create_no_key': ({'custom': consumer_mapping(80)}, False),
    'eks_launch_template_keeps_disk_size_when_off': ({'default': 'no-lt'}, False),
    'eks_launch_template_keeps_disk_size_when_on': ({'default': 'no-lt'}, False),
}


def root_mapping(change):
    """The launch template's block device mappings, reduced to the fields this feature sets."""
    after, unknown = change['after'], change.get('after_unknown', {})
    if unknown.get('block_device_mappings') is True:
        return 'unknown'
    mappings = after.get('block_device_mappings') or []
    if not mappings:
        return []
    if len(mappings) != 1:
        return mappings
    m, ebs = mappings[0], mappings[0]['ebs'][0]
    ebs_unknown = (unknown.get('block_device_mappings') or [{}])[0].get('ebs', [{}])[0]
    if ebs_unknown.get('kms_key_id') is True:
        return 'unknown'
    got = {'device_name': m['device_name'], 'volume_size': ebs['volume_size'], 'volume_type': ebs['volume_type'],
           'encrypted': ebs['encrypted'], 'kms_key_id': ebs['kms_key_id']}
    if ebs.get('delete_on_termination') is not None:
        got['delete_on_termination'] = ebs['delete_on_termination']
    return got


ASG_ROLE = 'arn:aws:iam::111111111111:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling'
USE_CONDITION = {
    'StringEquals': {'kms:CallerAccount': '111111111111', 'kms:ViaService': 'ec2.eu-central-1.amazonaws.com'},
    'ArnEquals': {'aws:PrincipalArn': ASG_ROLE},
}


def check_policy(policy):
    """Key administration for the account root; key use only by the Auto Scaling role, only through EC2."""
    statements = {s['Sid']: s for s in policy.get('Statement', [])}
    errors = []
    admin = statements.pop('AccountAdministration', None)
    if not admin or admin['Principal'] != {'AWS': 'arn:aws:iam::111111111111:root'}:
        errors.append('key policy has no account root administration statement')
    use = statements.pop('AutoScalingUseThroughEC2', None)
    grant = statements.pop('AutoScalingGrantsForAttachedVolumes', None)
    if not use or use.get('Condition') != USE_CONDITION or 'kms:CreateGrant' in use['Action']:
        errors.append(f'key use is not limited to the Auto Scaling role through EC2: {use}')
    if not grant or grant.get('Action') != 'kms:CreateGrant' or grant.get('Condition') != dict(USE_CONDITION, Bool={'kms:GrantIsForAWSResource': 'true'}):
        errors.append(f'grants are not limited to AWS resources for the Auto Scaling role through EC2: {grant}')
    for stmt in [admin, use, grant]:
        if stmt and stmt['Principal']['AWS'] not in ('*', 'arn:aws:iam::111111111111:root'):
            errors.append(f'key policy names principal {stmt["Principal"]}, which KMS rejects if it does not exist yet')
    if statements:
        errors.append(f'unexpected key policy statements: {sorted(statements)}')
    return errors


def check(name, plan):
    groups, expect_key = EXPECT[name]
    changes = {rc['address']: rc['change'] for rc in plan.get('resource_changes', [])
               if rc['change']['actions'] != ['no-op']}
    errors = []

    planned_groups = {a.split('"')[1] for a in changes if '.module.eks_managed_node_group["' in a
                      and a.endswith('.aws_eks_node_group.this[0]')}
    if planned_groups != set(groups):
        errors.append(f'managed node groups planned {sorted(planned_groups)}, expected {sorted(groups)}')

    for group, want in groups.items():
        lt, ng = changes.get(NG.format(group) + '.aws_launch_template.this[0]'), changes.get(NG.format(group) + '.aws_eks_node_group.this[0]')
        if want == 'no-lt':
            if lt is not None:
                errors.append(f'{group}: a launch template is planned, but EKS should build it')
            if ng is None or ng['after'].get('disk_size') != 50:
                errors.append(f'{group}: disk_size is {ng and ng["after"].get("disk_size")}, expected 50')
            continue
        if lt is None:
            errors.append(f'{group}: no launch template planned')
            continue
        got = root_mapping(lt)
        if isinstance(want, dict) and 'delete_on_termination' not in want and isinstance(got, dict):
            got.pop('delete_on_termination', None)
        if got != want:
            errors.append(f'{group}: root volume {json.dumps(got)}, expected {json.dumps(want)}')

    key = changes.get(KEY)
    if expect_key:
        if key is None or ALIAS not in changes:
            errors.append('the module key and alias are not planned')
        else:
            if key['after'].get('enable_key_rotation') is not True:
                errors.append('key rotation is not enabled')
            errors += check_policy(json.loads(key['after'].get('policy') or '{}'))
    elif key is not None or ALIAS in changes:
        errors.append('the module key is planned, but no group uses it')

    return errors


def main(path):
    plans = {}
    for line in open(path):
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if event.get('type') == 'test_plan' and event.get('@testfile', '').endswith('node_root_volume.tftest.hcl'):
            plans[event['@testrun']] = event['test_plan']

    status = 0
    for name in EXPECT:
        if name not in plans:
            print(f'FAIL {name}: no plan in the test output (did the run fail or get renamed?)')
            status = 1
            continue
        errors = check(name, plans[name])
        print(('FAIL ' if errors else 'ok   ') + name + ''.join('\n       ' + e for e in errors))
        status |= bool(errors)
    for name in sorted(set(plans) - set(EXPECT)):
        print(f'FAIL {name}: run has no expectation in {__file__}')
        status = 1
    return status


if __name__ == '__main__':
    sys.exit(main(sys.argv[1]))
