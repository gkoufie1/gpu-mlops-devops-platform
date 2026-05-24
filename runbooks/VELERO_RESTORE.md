# Runbook: Velero Cluster / Namespace Restore

## Symptoms
- Accidental namespace deletion
- PVC data loss
- Cluster migration required (DR scenario)
- Corrupted deployment state that cannot be rolled back via GitOps

## Diagnosis

```bash
# List available backups
velero backup get
velero backup get --label-selector schedule=daily
velero backup get --label-selector schedule=weekly

# Describe a specific backup
velero backup describe ml-platform-daily-<timestamp> --details

# Check backup logs for any partial failures
velero backup logs ml-platform-daily-<timestamp>
```

## Restore — Single Namespace

```bash
# Restore ml-platform namespace from most recent daily backup
BACKUP=$(velero backup get --label-selector schedule=daily -o json | \
  jq -r '.items | sort_by(.metadata.creationTimestamp) | last | .metadata.name')

echo "Restoring from: $BACKUP"

velero restore create restore-ml-platform-$(date +%Y%m%d) \
  --from-backup "$BACKUP" \
  --include-namespaces ml-platform \
  --wait

# Monitor restore status
velero restore describe restore-ml-platform-$(date +%Y%m%d) --details
velero restore logs restore-ml-platform-$(date +%Y%m%d)
```

## Restore — Specific Resources Only

```bash
# Restore only PVCs (data recovery without redeploying workloads)
velero restore create restore-pvcs-$(date +%Y%m%d) \
  --from-backup "$BACKUP" \
  --include-namespaces ml-platform \
  --include-resources persistentvolumeclaims,persistentvolumes \
  --wait

# Restore only secrets (ESO drift recovery alternative)
velero restore create restore-secrets-$(date +%Y%m%d) \
  --from-backup "$BACKUP" \
  --include-namespaces ml-platform \
  --include-resources secrets \
  --wait
```

## Restore — Full Cluster (DR Scenario)

```bash
# On the new cluster, install Velero with the same S3 bucket
./k8s/dr/velero-install.sh

# Wait for Velero to discover existing backups from S3
velero backup get

# Restore all namespaces from weekly backup
WEEKLY=$(velero backup get --label-selector schedule=weekly -o json | \
  jq -r '.items | sort_by(.metadata.creationTimestamp) | last | .metadata.name')

velero restore create full-cluster-restore \
  --from-backup "$WEEKLY" \
  --include-namespaces ml-platform,monitoring,external-secrets,argocd \
  --wait
```

## Post-Restore Validation

```bash
# Verify pods are running
kubectl get pods -n ml-platform
kubectl get pods -n monitoring

# Check PVC bindings
kubectl get pvc -n ml-platform

# Re-sync Argo CD (GitOps reconciliation after restore)
argocd app sync ml-platform

# Verify inference API health
kubectl port-forward svc/ml-inference-api-stable 8000:80 -n ml-platform &
curl http://localhost:8000/health
```

## Common Issues

### PVC restores as Released (not Bound)
```bash
# Remove the old claimRef from PV to allow rebinding
kubectl patch pv <pv-name> \
  -p '{"spec":{"claimRef":{"uid":null,"resourceVersion":null}}}'
```

### Namespace already exists (conflict)
```bash
# Delete conflicting resources first, then restore
kubectl delete namespace ml-platform
velero restore create ... --wait
```

### Backup StorageLocation not available
```bash
velero backup-location get
velero backup-location check --default
# Re-run velero-install.sh if BSL is Unavailable
```
