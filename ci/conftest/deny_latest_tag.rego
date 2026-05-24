package main

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  endswith(container.image, ":latest")
  msg := sprintf("Deployment '%s': container '%s' uses ':latest' tag — pin to a digest or immutable tag", [input.metadata.name, container.name])
}

deny[msg] {
  input.kind == "Job"
  container := input.spec.template.spec.containers[_]
  endswith(container.image, ":latest")
  msg := sprintf("Job '%s': container '%s' uses ':latest' tag", [input.metadata.name, container.name])
}

deny[msg] {
  input.kind == "DaemonSet"
  container := input.spec.template.spec.containers[_]
  endswith(container.image, ":latest")
  msg := sprintf("DaemonSet '%s': container '%s' uses ':latest' tag", [input.metadata.name, container.name])
}
