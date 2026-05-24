# Runbook: Argo Rollouts — Canary Rollback

## Symptoms
- Alert: `InferenceAPIHighErrorRate` or `InferenceAvailabilitySLOFastBurn`
- Argo Rollouts analysis shows `Failed` status
- `kubectl argo rollouts get rollout ml-inference-api -n ml-platform` shows canary degraded

## Diagnosis

```bash
# Install Argo Rollouts kubectl plugin if not present
curl -LO https://github.com/argoproj/argo-rollouts/releases/latest/download/kubectl-argo-rollouts-linux-amd64
sudo install kubectl-argo-rollouts-linux-amd64 /usr/local/bin/kubectl-argo-rollouts

# Check rollout status and history
kubectl argo rollouts get rollout ml-inference-api -n ml-platform --watch

# Check analysis run results
kubectl get analysisruns -n ml-platform
kubectl describe analysisrun <analysisrun-name> -n ml-platform

# Check canary pod logs
kubectl logs -l app=ml-inference-api,version=canary -n ml-platform --tail=100

# Check Prometheus metrics directly
# Error rate:
# sum(rate(http_requests_total{status=~"5.."}[2m])) / sum(rate(http_requests_total[2m]))
# P99 latency:
# histogram_quantile(0.99, sum(rate(http_request_duration_seconds_bucket[2m])) by (le))
```

## Immediate Rollback

```bash
# Abort the current rollout — immediately shifts all traffic back to stable
kubectl argo rollouts abort ml-inference-api -n ml-platform

# Verify rollback — stable replicas should be back at 100%
kubectl argo rollouts get rollout ml-inference-api -n ml-platform

# Once incident is resolved, retry the rollout with the fix
kubectl argo rollouts retry rollout ml-inference-api -n ml-platform
```

## Manual Traffic Override (if automatic rollback fails)

```bash
# Set weight to 0% canary manually
kubectl argo rollouts set weight ml-inference-api 0 -n ml-platform

# Force promote stable (skip analysis — use only in emergency)
kubectl argo rollouts promote ml-inference-api --full -n ml-platform
```

## Root Cause Investigation

```bash
# Compare stable vs canary image
kubectl get rollout ml-inference-api -n ml-platform -o jsonpath='{.spec.template.spec.containers[0].image}'

# Check AnalysisTemplate thresholds
kubectl get analysistemplate inference-success-rate -n ml-platform -o yaml

# Review recent deployment commits
git log --oneline -10
git diff HEAD~1 docker/inference-api/
```

## Post-Rollback Steps
1. Fix the issue in the canary image (code, dependencies, config)
2. Build and push a new image to ECR via CI pipeline
3. Update the Rollout image reference
4. Re-deploy — Argo Rollouts will start a new canary sequence

## Recovery Validation
```bash
kubectl argo rollouts get rollout ml-inference-api -n ml-platform
# Phase should be: Healthy
# Stable replicas: 4/4

kubectl get pods -n ml-platform -l app=ml-inference-api
curl -s http://<inference-svc>/health | jq .
```
