# Implementation Plan: ADOT collector scheduling priority

## Summary
Add an opt-in collector priority without replacing generated or custom Helm values. The supporting collector chart first gains a priorityClassName field, then the EKS module exposes a narrowly typed optional setting and adds a separate Helm values document. Consumer adoption follows published releases.

## Technical Context
Terraform, AWS/Kubernetes/Helm providers with their existing constraints; Helm chart 0.15.5 becomes 0.15.6. Python unittest and native Terraform mocked-provider tests verify behavior without cloud credentials. No production apply, merge, or release publishing is included. Explicit null keeps the existing Helm values list unchanged.

## Constitution Check
PASS: shared governance and local constitution consulted; Spec Kit specify -> plan -> tasks -> implement runs in terraform-aws-eks. Scope is the existing ADOT wrapper and supporting chart, authorized by the request to fix collector scheduling. No new resource model, IAM, provider changes, broad pass-through or required-input change. New ability is supported: Kubernetes pod priority via the existing Helm release, documented at https://kubernetes.io/docs/concepts/scheduling-eviction/pod-priority-preemption/ . Group the optional priority_class_name under adot_config and document all fields of the touched grouped declarations inline. Public artifacts contain no customer names, accounts, hosts or internal URLs. Review every diff before push.

## Project Structure
- Supporting chart: charts/adot-exporter-for-eks-on-ec2/{Chart.yaml,values.yaml,templates/adot-collector/daemonset.yaml,README.md,tests/} in aws-otel-helm-charts.
- Module: variables.tf; modules/adot/{variables.tf,main.tf,README.md,tests/,examples/}; examples/eks-with-adot/; README.md.
- CI: extend the existing Terraform Test workflow to run the ADOT tests, preserving its responsibility.
- Design evidence: this spec package, research.md, data-model.md, contracts/priority.md, quickstart.md.

## Compatibility, delivery and risk
No priority is selected by default. Explicit priority is a final values document, preserving existing generated/custom configuration. Require published chart 0.15.6 before merging the module release; then pin the released EKS module in the consumer. PriorityClass must already exist. Raising priority may evict application pods: review replicas/PDBs and capacity, approve the exact rollout separately, then observe all collectors ready and the next node replacement. Rollback removes priority selection and restores previous released pins; previously evicted pods still need recovery checks.

## Baseline and validation
Docs, examples, pre-commit, CI and release mechanisms exist. ADOT has legacy tests only; add root-discovered native tests within the ADOT submodule and execute from its existing test workflow. Keep unrelated baseline issues out of scope. Run chart lint and default/configured render comparisons, Terraform fmt/validate/test for the ADOT module, YAML and no-local-path checks, and source/metadata review. Render with the full current collector values privately to prove only scheduling priority changes. No live state is copied into Git.

## Complexity Tracking
A chart release is needed because existing templates do not expose pod priority. A configuration-only override cannot affect rendered pods. Reuse the existing Helm release instead of managing the same DaemonSet from a second resource.
