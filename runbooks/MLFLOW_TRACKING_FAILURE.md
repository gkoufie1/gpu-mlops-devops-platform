# Runbook: MLflow Tracking Server Failure

## Symptoms
- Training jobs failing with `MlflowException: Failed to connect to tracking server`
- `kubectl get pods -n ml-platform -l app=mlflow-tracking` shows CrashLoopBackOff or 0/1 Ready
- MLflow UI unreachable via port-forward

## Diagnosis

```bash
# Check pod status
kubectl get pods -n ml-platform -l app=mlflow-tracking
kubectl describe pod -l app=mlflow-tracking -n ml-platform

# Check logs
kubectl logs -l app=mlflow-tracking -n ml-platform --tail=100

# Check PVC
kubectl get pvc mlflow-artifacts -n ml-platform
kubectl describe pvc mlflow-artifacts -n ml-platform

# Check secrets are synced
kubectl get secret mlflow-tracking-secrets -n ml-platform
kubectl get externalsecret mlflow-tracking-secrets -n ml-platform

# Test connectivity from a training pod
kubectl run debug-tmp --rm -it --image=curlimages/curl --restart=Never -- \
  curl -s http://mlflow-tracking.ml-platform.svc.cluster.local:5000/health
```

## Common Root Causes and Fixes

### 1. SQLite DB Corruption (PVC issue)
```bash
# Check if PVC is mounted and writable
kubectl exec -it $(kubectl get pod -l app=mlflow-tracking -n ml-platform -o jsonpath='{.items[0].metadata.name}') \
  -n ml-platform -- ls -la /mlflow/

# If corrupted — restore from Velero backup (see VELERO_RESTORE.md)
# Or start fresh (loses experiment history):
kubectl delete pod -l app=mlflow-tracking -n ml-platform
# If PVC data is corrupted, delete PVC and recreate:
# kubectl delete pvc mlflow-artifacts -n ml-platform
# kubectl apply -f k8s/mlops/mlflow-pvc.yaml
```

### 2. S3 Artifact Store Access Denied
```bash
# Check IRSA annotation on the SA
kubectl describe sa ml-platform-sa -n ml-platform

# Test S3 access from the MLflow pod
kubectl exec -it $(kubectl get pod -l app=mlflow-tracking -n ml-platform -o jsonpath='{.items[0].metadata.name}') \
  -n ml-platform -- aws s3 ls s3://$(kubectl get secret training-job-secrets -n ml-platform \
  -o jsonpath='{.data.S3_ARTIFACT_BUCKET}' | base64 -d)/

# If AccessDenied — verify IAM policy and re-run IRSA setup
./infrastructure/iam/irsa-setup.sh
```

### 3. OOMKilled
```bash
kubectl describe pod -l app=mlflow-tracking -n ml-platform | grep -A 5 OOMKilled

# Fix: increase memory limits in mlflow-deployment.yaml
# limits.memory: 4Gi
kubectl set resources deployment mlflow-tracking \
  -n ml-platform \
  --limits=memory=4Gi \
  --requests=memory=1Gi
```

### 4. Secrets Not Synced (ESO)
```bash
# See EXTERNAL_SECRETS_DRIFT.md for full diagnosis
kubectl get externalsecret mlflow-tracking-secrets -n ml-platform
# If SecretSyncedError — force resync
kubectl annotate externalsecret mlflow-tracking-secrets \
  -n ml-platform force-sync=$(date +%s) --overwrite
```

## Training Job Resilience (Non-Fatal MLflow Failures)

If MLflow is temporarily unavailable and training must not block:

```bash
# Set env var to disable tracking for one-off run
kubectl set env job/ml-training-job \
  MLFLOW_TRACKING_URI=noop \
  -n ml-platform
```

## Recovery Validation

```bash
kubectl rollout status deployment mlflow-tracking -n ml-platform

# Port-forward and access UI
kubectl port-forward svc/mlflow-tracking 5000:5000 -n ml-platform &
curl http://localhost:5000/health
# Open http://localhost:5000 in browser — should show Experiments list
```
