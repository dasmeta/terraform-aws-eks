# Feature Specification: ADOT collector scheduling priority

**Created**: 2026-12-03
**Status**: Ready for implementation
**Scope**: terraform-aws-eks and the supporting aws-otel-helm-charts collector chart.

## User Scenarios & Testing

### User Story 1 — Preserve collector capacity (Priority: P1)
An operator can give node telemetry collectors a previously approved scheduling priority so ordinary workloads cannot permanently crowd them out during node replacement.
**Independent test**: render the collector with an existing priority and verify its pod scheduling settings and unchanged collector configuration.
**Acceptance scenarios**:
1. Given an explicitly selected priority, the deployed collector references that existing priority.
2. Given no priority selection, existing scheduling behavior is preserved.

### User Story 2 — Preserve collection settings (Priority: P1)
An operator keeps namespace filters, metrics, resources, authentication and custom configuration while choosing scheduling priority.
**Independent test**: compare generated and custom configurations before and after the priority override.

### Edge Cases
- Omitted/null priority preserves the prior values document.
- Custom collector configuration remains intact when priority is configured.
- The chosen priority must exist before rollout.
- Priority may cause lower-priority workloads to be evicted; production rollout requires separate approval.

## Requirements
- FR-001: Expose a single optional collector priority setting; retain existing defaults and required inputs.
- FR-002: Apply it to the collector pod without replacing collection settings.
- FR-003: Support existing generated and custom collector configuration.
- FR-004: Deliver chart support before adopting it in the module.
- FR-005: Keep provider constraints and IAM permissions unchanged.
- FR-006: Document rollout risk, release ordering and rollback.

## Success Criteria
- Default rendering remains equivalent to the current deployment.
- Explicit priority reaches the collector with all other collection settings retained.
- Automated checks cover default, explicit-priority and custom-configuration cases.
- Live acceptance after approval: every desired collector is ready, none stays unscheduled, and the alert stays clear for 30 minutes and through the next representative replacement cycle.

## Assumptions
The operator authorizes implementation and review branches. Publishing releases, merging and changing production require their separate authorization. No production apply is part of this implementation.
