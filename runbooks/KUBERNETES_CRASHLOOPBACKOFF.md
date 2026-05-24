# Runbook: KUBERNETES CRASHLOOPBACKOFF

## Purpose

Use this runbook to diagnose and resolve KUBERNETES CRASHLOOPBACKOFF incidents in a GPU/MLOps Kubernetes environment.

## Symptoms

- Workload is slow, unavailable, or failing.
- Alerts appear in Prometheus/Grafana.
- Users or data scientists report pipeline failures.

## Initial Triage

```bash
kubectl get nodes -o wide
kubectl get pods -A
kubectl get events -A --sort-by=.lastTimestamp | tail -50
kubectl top nodes || true
kubectl top pods -A || true
```

## Linux Host Checks

```bash
uptime
free -h
df -h
top
htop
journalctl -xe --no-pager | tail -100
```

## GPU Checks

```bash
nvidia-smi || true
kubectl describe nodes | grep -i "nvidia.com/gpu" -A 5 || true
kubectl logs -n monitoring -l app=dcgm-exporter --tail=100 || true
```

## Kubernetes Workload Checks

```bash
kubectl describe pod <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace> --all-containers=true --tail=200
kubectl get events -n <namespace> --sort-by=.lastTimestamp | tail -50
```

## Common Root Causes

- Insufficient CPU, memory, disk, or GPU capacity.
- Missing GPU node labels or taints/tolerations.
- Incorrect Docker image or dependency issue.
- Broken readiness/liveness probe.
- Network policy or DNS issue.
- IAM/RBAC permission issue.
- Driver, CUDA, or NVIDIA device plugin mismatch.

## Recovery Actions

1. Confirm scope and impact.
2. Capture logs and metrics before restarting.
3. Restart only the affected workload if safe.
4. Scale replicas or node group if capacity-related.
5. Roll back recent deployment if regression-related.
6. Document root cause and prevention.

## Useful Commands

```bash
kubectl rollout status deployment/<deployment> -n <namespace>
kubectl rollout undo deployment/<deployment> -n <namespace>
kubectl scale deployment/<deployment> --replicas=3 -n <namespace>
kubectl delete pod <pod-name> -n <namespace>
```

## RCA Template

- Incident title:
- Date/time:
- Severity:
- Impact:
- Detection method:
- Root cause:
- Resolution:
- Prevention:
- Follow-up tasks:
