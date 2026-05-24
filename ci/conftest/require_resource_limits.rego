package main

workload_kinds := {"Deployment", "Job", "DaemonSet", "StatefulSet", "CronJob"}

containers(input) = containers {
  input.kind == "CronJob"
  containers := input.spec.jobTemplate.spec.template.spec.containers
} else = containers {
  containers := input.spec.template.spec.containers
}

deny[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  not container.resources.limits.cpu
  msg := sprintf("%s '%s': container '%s' is missing resources.limits.cpu", [input.kind, input.metadata.name, container.name])
}

deny[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  not container.resources.limits.memory
  msg := sprintf("%s '%s': container '%s' is missing resources.limits.memory", [input.kind, input.metadata.name, container.name])
}

deny[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  not container.resources.requests.cpu
  msg := sprintf("%s '%s': container '%s' is missing resources.requests.cpu", [input.kind, input.metadata.name, container.name])
}

deny[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  not container.resources.requests.memory
  msg := sprintf("%s '%s': container '%s' is missing resources.requests.memory", [input.kind, input.metadata.name, container.name])
}
