# Validation

- Collector chart regression reproduced before the template change; configured-priority render failed.
- Chart tests: 2 passed. Helm lint: passed (optional icon notice only).
- Full private existing-value render: collection settings and resource fields unchanged; expected differences are selected pod priority, chart-version labels and their derived config checksum. No private values were copied to Git.
- ADOT submodule terraform validate: passed.
- Native mocked-provider tests on CI Terraform 1.13.0: 3 passed. Covers unchanged default, generated config preservation and custom values preservation. Existing aws_region.name deprecation warning is outside scope.
- Terraform fmt checks, git diff --check and no-local-path check passed.
- No chart publication, module release, consumer adoption or live rollout has occurred. Required chart 0.15.6 release is pending.

## Rollout guard
Other resource-requesting node DaemonSets must have an appropriate priority too; otherwise priority-based recovery can move starvation to another node agent. Determine their declarative owner and review the joint rollout before production. Server dry-runs of the selected existing priority on the affected node agents are admission checks only, not deployment evidence. Priority may preempt application pods and disruption budgets are best-effort during preemption.

## Existing repository-wide documentation drift
The all-files commit hook regenerates unrelated legacy README files with the installed terraform-docs version. Those unrelated edits were restored. The same terraform_docs hook was run successfully for all changed Terraform directories; the all-files docs invocation is skipped for this commit while all other configured commit hooks still run. No secret, formatting, YAML or source checks are skipped.

## Review branches
- Supporting chart: https://github.com/dasmeta/aws-otel-helm-charts/pull/8 (render CI passed).
- EKS integration: https://github.com/dasmeta/terraform-aws-eks/pull/168 (draft pending chart publication; remote CI status is separate from local verification).
- Private operational handoff and exact rollout approval request recorded separately. No production changes performed.
