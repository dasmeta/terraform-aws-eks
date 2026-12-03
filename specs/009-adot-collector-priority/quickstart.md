# Verification and rollout
1. Run the chart unittest script and helm lint for the collector chart.
2. Run terraform init -backend=false, terraform validate and terraform test in modules/adot.
3. Render the new chart with existing collector values and an approved priority; compare with the old render and require that only pod priority and chart-version metadata differ.
4. After chart and module releases, update the consumer module pin and adot_config.priority_class_name to an existing approved class. Generate Terraform from source YAML and review the remote plan.
5. Obtain exact rollout approval before applying. Verify collector readiness for 30 minutes and through the next representative replacement cycle. Review application health because lower-priority pods may be evicted.
