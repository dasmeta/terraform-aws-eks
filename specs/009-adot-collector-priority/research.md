# Research
- Karpenter includes DaemonSet overhead but does not reserve it after node launch: https://karpenter.sh/v1.14/concepts/scheduling/#daemonset-overhead . Priority protects node agents from equal-priority workload competition, with potential preemption risk.
- Existing chart 0.15.5 ignores priorityClassName values. Add conditional pod priority with an empty default; preserve all current manifest fields.
- Existing adot_config.helm_values replaces complete generated values. Append a final priority-only values document for generated and custom modes, instead of replacing either.
- Use existing PriorityClasses; module does not create, select or change them by default.
- Release sequence: chart 0.15.6 -> EKS module release -> consumer pin/configuration. Shared changes remain review branches until separately approved.
