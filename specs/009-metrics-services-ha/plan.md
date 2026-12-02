# Plan: Bounded metrics HA inputs

## Scope and approval
Extend root metrics_server/kube_state_metrics plus modules/metrics-server. Operator authorised supporting module PRs. Existing consumers must retain defaults, selectors, resource addresses and ownership; no chart/provider upgrade or production operation. No public client data.

## Technical context and research
Terraform/Helm existing repository versions. Metrics-server chart7.4.12 uses replicas/pdb/affinity/resources. Kube-state-metrics7.8.1 uses replicas/podDisruptionBudget/affinity/resources. Retain the existing release names/namespaces. Multiple exporter replicas require a consumer scrape policy that preserves one dataset; no sharding or scrape-mode default changes in this module change.

## Constitution and baseline checks
Follow repository constitution and shared Terraform module standards. Extend mode; new optional inputs are supported by the already-required Helm values API, with no deprecated/new provider ability. Existing wrappers, version floors and automation remain unchanged. Group only HA controls, nullable=false, optional fields default null and omitted from chart overlays. Every field has an inline description. Do not expose unrestricted chart settings. Existing tests/docs/CI patterns are reused; unrelated legacy layout gaps are not expanded. No breaking/default change intended.

## Design
Map only replicas/resources/affinity/pod_disruption_budget into the existing chart's keys. Filter null fields; omit empty overlays. Test omission, explicit root null, two replicas with heterogeneous nested values and matching PDB resources. In EKS, the nearest child module validates metrics-server replicas; root handles its directly owned exporter. AWS wrapper forwards only a constructed onpremise extra_configs object, preserving onpremise defaults.

## Changes and validation
Change existing main.tf/variables.tf and a scoped locals file only as needed; update README, neutral examples and native tests in tests/. Use terraform init -backend=false, fmt/validate and targeted mock plan tests; render exact charts to verify the resulting placement/PDB/replicas. Record unavailable checks honestly. No automation changes or state moves.

## Delivery
One supporting PR in this repository; deployment waits for reviewed module releases and a reviewed consumer plan. No release tag is invented. Consumer identity/scrape/runtime checks remain required.
