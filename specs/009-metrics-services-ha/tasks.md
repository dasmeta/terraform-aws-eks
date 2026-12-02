# Tasks

- [x] T001 Confirm compatible bounded grouped HA inputs and exact owned chart keys in spec.md/plan.md.
- [x] T002 Add optional grouped HA controls and wire only configured values in variables.tf/main.tf/locals.
- [x] T003 Add native tests for omitted/null/default and heterogeneous HA settings in tests/metrics_ha.tftest.hcl.
- [x] T004 Add neutral examples/metrics-ha/0-setup.tf and1-example.tf and README guidance.
- [x] T005 Run fmt, init/validate, targeted tests and exact-chart checks; record limits in validation.md.
- [x] T006 Review public metadata/diff and open one supporting PR without deployment.

Dependencies: T001 precedes source changes; T002→T003/T004→T005→T006. No live operation or version release is included.
