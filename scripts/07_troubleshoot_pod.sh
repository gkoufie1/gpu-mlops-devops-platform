#!/usr/bin/env bash
set -euo pipefail
NAMESPACE=${1:-ml-platform}
POD=${2:-}
if [[ -z "$POD" ]]; then
  echo "Usage: $0 <namespace> <pod-name>"
  exit 1
fi
kubectl describe pod "$POD" -n "$NAMESPACE"
kubectl logs "$POD" -n "$NAMESPACE" --all-containers=true --tail=200 || true
kubectl get events -n "$NAMESPACE" --sort-by=.lastTimestamp | tail -50
