# Tasks: ADOT collector scheduling priority

## Phase 1: Setup
- [x] T001 Inspect existing chart/module and complete spec and design evidence in specs/009-adot-collector-priority/.

## Phase 2: Chart foundation
- [x] T002 [US1] Add a regression render test in charts/adot-exporter-for-eks-on-ec2/tests/test_priority.py in the supporting chart repository.
- [x] T003 [US1] Add nullable/empty opt-in priority support in the collector chart values.yaml and templates/adot-collector/daemonset.yaml; update Chart.yaml and README.md.

## Phase 3: Preserve collector configuration
- [x] T004 [US2] Add native default, explicit-priority and custom-values tests in modules/adot/tests/priority_class.tftest.hcl.
- [x] T005 [US2] Add optional priority_class_name in variables.tf and modules/adot/variables.tf and append a priority-only values document in modules/adot/main.tf.
- [x] T006 [US2] Update module/root documentation and examples for priority and the chart release prerequisite.
- [x] T007 [US2] Run the ADOT native tests from .github/workflows/terraform-test.yaml.

## Phase 4: Review and handoff
- [x] T008 Validate chart rendering with existing private collector values, Terraform formatting/validation/tests and public-source hygiene; record results in specs/009-adot-collector-priority/validation.md.
- [ ] T009 Review diffs and create separate chart/module PRs with release ordering and rollback notes.
- [ ] T010 Update the private operational record with PRs, remaining release/adoption gates, exact rollout validation and no-deployment status.

## Dependencies & execution
T001 -> T002 -> T003 -> T004 -> T005 -> T006 -> T007 -> T008 -> T009 -> T010. Chart and module source changes are sequential; independent read-only validation can run concurrently. Do not publish or adopt an unreleased version as though deployed. Production operations remain a separately approved phase, outside this task list.
