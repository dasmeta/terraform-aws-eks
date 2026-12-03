# Data model

CollectorConfig gains optional nullable priority_class_name. It references an existing Kubernetes PriorityClass. Helm receives priority under adotCollector.daemonSet.priorityClassName; existing resource addresses and collection configuration are retained.
