# Decisions

Use bounded optional groups rather than unrestricted values passthrough. Null fields preserve existing chart defaults and no extra release owner is created. Metrics-server replicas each scrape the full cluster; memory sizing is per-replica. Kube-state-metrics full replicas must not be blindly summed. Exact chart sources: https://github.com/bitnami/charts/tree/main/bitnami/metrics-server and https://github.com/prometheus-community/helm-charts/tree/kube-state-metrics-7.8.1/charts/kube-state-metrics .
