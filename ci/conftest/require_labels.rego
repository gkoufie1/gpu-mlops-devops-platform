package main

required_labels := {"app", "version"}

workload_kinds := {"Deployment", "Job", "DaemonSet", "StatefulSet"}

warn[msg] {
  workload_kinds[input.kind]
  label := required_labels[_]
  not input.spec.template.metadata.labels[label]
  msg := sprintf("%s '%s': pod template is missing recommended label '%s'", [input.kind, input.metadata.name, label])
}

deny[msg] {
  input.kind == "Service"
  not input.spec.selector
  msg := sprintf("Service '%s' has no selector — it will not route traffic", [input.metadata.name])
}
