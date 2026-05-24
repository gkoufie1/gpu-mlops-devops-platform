#!/usr/bin/env bash
# Install Velero for K8s cluster backup and restore (EKS + S3 + IRSA).
# Prerequisites: kubectl configured, AWS CLI, Helm, IRSA role for velero SA exists.
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-gpu-mlops-devops-platform}"
REGION="${AWS_REGION:-us-east-1}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

VELERO_BUCKET=$(aws s3api list-buckets --query "Buckets[?starts_with(Name,'gpu-mlops-velero-')].Name | [0]" --output text)
VELERO_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/VeleroRole-${CLUSTER_NAME}"

if [[ -z "$VELERO_BUCKET" || "$VELERO_BUCKET" == "None" ]]; then
  echo "ERROR: No Velero S3 bucket found. Run Terraform first (output: velero_bucket)."
  exit 1
fi

echo "==> Velero bucket:   $VELERO_BUCKET"
echo "==> Velero IAM role: $VELERO_ROLE_ARN"

helm repo add vmware-tanzu https://vmware-tanzu.github.io/helm-charts
helm repo update

helm upgrade --install velero vmware-tanzu/velero \
  --namespace velero \
  --create-namespace \
  --version "~5.0" \
  --set configuration.provider=aws \
  --set configuration.backupStorageLocation.name=default \
  --set configuration.backupStorageLocation.bucket="$VELERO_BUCKET" \
  --set configuration.backupStorageLocation.config.region="$REGION" \
  --set configuration.volumeSnapshotLocation.name=default \
  --set configuration.volumeSnapshotLocation.config.region="$REGION" \
  --set serviceAccount.server.annotations."eks\.amazonaws\.com/role-arn"="$VELERO_ROLE_ARN" \
  --set initContainers[0].name=velero-plugin-for-aws \
  --set initContainers[0].image=velero/velero-plugin-for-aws:v1.9.0 \
  --set initContainers[0].volumeMounts[0].mountPath=/target \
  --set initContainers[0].volumeMounts[0].name=plugins \
  --set credentials.useSecret=false \
  --wait

echo ""
echo "==> Velero installed. Apply backup schedules:"
echo "    kubectl apply -f k8s/dr/velero-backup-schedule.yaml"
echo ""
echo "==> Test backup:"
echo "    velero backup create manual-test --include-namespaces ml-platform --wait"
echo "    velero backup describe manual-test --details"
