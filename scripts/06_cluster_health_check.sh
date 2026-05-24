#!/usr/bin/env bash
set -euo pipefail
kubectl get nodes -o wide
kubectl get pods -A
kubectl top nodes || true
kubectl top pods -A || true
kubectl describe nodes | grep -i "nvidia.com/gpu" -A 5 || true
