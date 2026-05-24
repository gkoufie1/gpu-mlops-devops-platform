package main

workload_kinds := {"Deployment", "Job", "DaemonSet", "StatefulSet"}

containers(input) = cs {
  cs := input.spec.template.spec.containers
}

init_containers(input) = cs {
  cs := input.spec.template.spec.initContainers
} else = [] { true }

deny[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  container.securityContext.privileged == true
  msg := sprintf("%s '%s': container '%s' runs as privileged — not allowed", [input.kind, input.metadata.name, container.name])
}

deny[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  container.securityContext.allowPrivilegeEscalation == true
  msg := sprintf("%s '%s': container '%s' has allowPrivilegeEscalation=true", [input.kind, input.metadata.name, container.name])
}

deny[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  not container.securityContext.readOnlyRootFilesystem
  msg := sprintf("%s '%s': container '%s' does not set readOnlyRootFilesystem=true", [input.kind, input.metadata.name, container.name])
}

warn[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  not container.securityContext.runAsNonRoot
  msg := sprintf("%s '%s': container '%s' should set runAsNonRoot=true", [input.kind, input.metadata.name, container.name])
}

warn[msg] {
  workload_kinds[input.kind]
  container := containers(input)[_]
  not container.securityContext.seccompProfile
  msg := sprintf("%s '%s': container '%s' should define a seccompProfile", [input.kind, input.metadata.name, container.name])
}
