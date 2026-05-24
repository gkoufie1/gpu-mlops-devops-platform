# Runbook: External Secrets Operator — Secret Sync Failure / Drift

## Symptoms
- Pods failing with `CreateContainerConfigError` or `Error: secret not found`
- `kubectl get externalsecret -n ml-platform` shows `SecretSyncedError` or `Stale` status
- Application logs show `missing environment variable` or `authentication failure`

## Diagnosis

```bash
# Check ExternalSecret status
kubectl get externalsecret -n ml-platform
kubectl describe externalsecret inference-api-secrets -n ml-platform

# Check ESO controller logs
kubectl logs -n external-secrets -l app.kubernetes.io/name=external-secrets --tail=100

# Check SecretStore connectivity
kubectl get clustersecretstore
kubectl describe clustersecretstore aws-secrets-manager

# Check if the underlying K8s Secret was created
kubectl get secret inference-api-secrets -n ml-platform
kubectl get secret mlflow-tracking-secrets -n ml-platform

# Verify IRSA annotation on ESO ServiceAccount
kubectl describe sa external-secrets-sa -n external-secrets
```

## Common Root Causes and Fixes

### 1. IRSA Role Not Annotated / Token Expired
```bash
kubectl describe sa external-secrets-sa -n external-secrets
# Should show: eks.amazonaws.com/role-arn annotation

# Re-annotate if missing
kubectl annotate sa external-secrets-sa -n external-secrets \
  "eks.amazonaws.com/role-arn=arn:aws:iam::ACCOUNT_ID:role/ESORole-gpu-mlops-devops-platform" \
  --overwrite

# Restart ESO pods to pick up new token
kubectl rollout restart deployment external-secrets -n external-secrets
```

### 2. AWS Secret Does Not Exist Yet
```bash
# Create the missing secret in Secrets Manager
aws secretsmanager create-secret \
  --name gpu-mlops/inference/api-keys \
  --secret-string '{"MODEL_API_KEY":"placeholder","DB_PASSWORD":"placeholder"}' \
  --region us-east-1

# Force ESO refresh
kubectl annotate externalsecret inference-api-secrets \
  -n ml-platform \
  force-sync=$(date +%s) \
  --overwrite
```

### 3. IAM Policy Missing Permission
```bash
# Test assume-role and secret access manually
aws sts assume-role \
  --role-arn arn:aws:iam::ACCOUNT_ID:role/ESORole-gpu-mlops-devops-platform \
  --role-session-name eso-test

# Simulate the GetSecretValue call
aws secretsmanager get-secret-value \
  --secret-id gpu-mlops/inference/api-keys \
  --region us-east-1

# If AccessDenied — update the IAM policy
aws iam create-policy-version \
  --policy-arn arn:aws:iam::ACCOUNT_ID:policy/ESOPolicy-gpu-mlops-devops-platform \
  --policy-document file://infrastructure/iam/external-secrets-operator-policy.json \
  --set-as-default
```

### 4. Secret Version / Property Key Mismatch
```bash
# Check secret structure in Secrets Manager
aws secretsmanager get-secret-value \
  --secret-id gpu-mlops/inference/api-keys \
  --query SecretString --output text | jq .

# Compare against ExternalSecret remoteRef.property fields
kubectl get externalsecret inference-api-secrets -n ml-platform -o yaml
```

### 5. Force Full Resync
```bash
# Delete and let ESO recreate the K8s Secret
kubectl delete secret inference-api-secrets -n ml-platform

# ESO will recreate on next sync cycle (refreshInterval: 1h by default)
# Force immediate: annotate with force-sync
kubectl annotate externalsecret inference-api-secrets \
  -n ml-platform \
  force-sync=$(date +%s) --overwrite
```

## Recovery Validation
```bash
kubectl get externalsecret -n ml-platform    # STATUS should be SecretSynced
kubectl get secret inference-api-secrets -n ml-platform    # Should exist
kubectl rollout restart deployment ml-inference-api -n ml-platform
kubectl rollout status deployment ml-inference-api -n ml-platform
```
