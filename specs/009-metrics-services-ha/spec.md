# Specification: Bounded metrics-service HA controls

Created: 2026-12-02. Scope: existing metrics-server and kube-state-metrics releases.

## User scenarios and acceptance

1. An existing consumer omitting all new controls retains identical chart values, workload identities, namespace, selector and metric collection behavior.
2. A consumer requesting two full replicas, resource settings, required host affinity and a disruption budget gets those values at the existing release through metrics_server and kube_state_metrics, without a second owner or state migration.
3. Invalid replica counts are rejected at the nearest resource boundary when supported; omitted optional fields never erase existing defaults. A root null optional group behaves like omission.

## Functional requirements

- Add only optional grouped replicas, resources, affinity and pod_disruption_budget controls with inline descriptions. Translate these into the owned chart keys. Do not expose unrelated chart settings, alter provider floors or change release/chart versions.
- Preserve full-replica semantics: do not enable sharding or claim that two exporter endpoints can be blindly summed. Consumer must validate a stable single-dataset scrape/failover pattern.
- Preserve prior caller inputs, chart defaults, metric allowlists, resource addresses and ownership.
- Include native plan tests, neutral example usage, docs and exact render/validation evidence. No live provisioning or destructive operation.

## Success criteria

Defaults produce no new values overlay. Configured HA values reach the existing release unchanged except documented chart-key translation. Native tests exercise omission and heterogeneous nested HA values; rendered chart selectors/PDB/replicas are coherent. Limitations are explicit.

## Assumptions

The operator explicitly requested supporting module PRs. This is extend mode; common HA knobs are a bounded optional interface, not unrestricted chart passthrough. No controller leader election or production configuration is added here. Public artifacts use generic names only.
