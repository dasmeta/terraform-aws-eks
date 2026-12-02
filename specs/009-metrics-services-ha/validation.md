# Validation — 2026-12-02

## Passed

- `terraform init -backend=false` and `terraform validate` completed. Existing repository validation warnings remain; no provider/chart versions are changed.
- Scoped `terraform fmt -check`, `git diff --check` and all repository pre-commit hooks passed. Generated documentation was retained only for changed modules/examples; unrelated baseline table reformatting was excluded.
- 6 native mock tests passed: 3 metrics-server child cases (omission, HA settings and original APIService/resources, zero replicas rejected) and 3 root exporter cases (real Helm values, root null, fractional replicas rejected).
- `uv run --with 'python-hcl2<8' python tests/check_metrics_ha_wiring.py` passed (2 structural forwarding checks).
- Exact chart compatibility was checked with kube-state-metrics 7.8.1 and metrics-server 7.4.12: two replicas, minAvailable=1, no simultaneous maxUnavailable, native PDB selector matching the Deployment and required host anti-affinity rendered correctly. Existing executable arguments were retained; metrics-server full-replica resource limits were retained. These were local Helm renders using captured values, not a cloud plan.
- Independent review found no Required change; its recommended forwarding coverage gap was addressed by the HCL regression checks. New files and public metadata were scanned for private identifiers and credentials.

## Reproduction and limits

The child suite plans the real metrics-server Helm resource. Root tests plan the real exporter Helm resource with unrelated legacy add-ons disabled under create=false; AWS, Kubernetes and Helm providers are mocked. A separate HCL check covers root-to-child forwarding and the real exporter values expression.

Run `terraform test -filter=tests/metrics_ha.tftest.hcl` and `terraform test -filter=tests/metrics_server_ha.tftest.hcl` after initialization with a mock-capable Terraform release. Native checks ran with Terraform 1.15.7. No apply, cloud write, module release, production failover, eviction or live scrape-count comparison was performed.

Chart renders and mock tests do not establish end-to-end availability. Consumers must verify one logical dataset when using full exporter replicas, sufficient eligible hosts, per-replica sizing, PDB behavior and metrics API/consumer freshness before rollout. Released versions and a reviewed consumer plan are required for adoption.

Supporting draft PR published as Adeline: https://github.com/dasmeta/terraform-aws-eks/pull/167 . No merge, tag or deployment was performed.
