#!/usr/bin/env bash
# Sets up IRSA (IAM Roles for Service Accounts) for all platform workloads.
# Prerequisites: cluster created, OIDC provider associated, AWS CLI + eksctl configured.
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-gpu-mlops-devops-platform}"
REGION="${AWS_REGION:-us-east-1}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
OIDC_ISSUER=$(aws eks describe-cluster --name "$CLUSTER_NAME" --region "$REGION" \
  --query "cluster.identity.oidc.issuer" --output text)
OIDC_ID=$(echo "$OIDC_ISSUER" | sed 's|https://||')

echo "==> Cluster:      $CLUSTER_NAME"
echo "==> Region:       $REGION"
echo "==> Account ID:   $ACCOUNT_ID"
echo "==> OIDC issuer:  $OIDC_ISSUER"

# --- Associate OIDC provider (idempotent) ---
eksctl utils associate-iam-oidc-provider \
  --cluster "$CLUSTER_NAME" \
  --region "$REGION" \
  --approve

# -----------------------------------------------------------------------
# Helper: create IAM policy if it doesn't exist
# -----------------------------------------------------------------------
create_policy() {
  local name="$1"
  local file="$2"
  if aws iam get-policy --policy-arn "arn:aws:iam::${ACCOUNT_ID}:policy/${name}" \
       --query "Policy.PolicyName" --output text 2>/dev/null | grep -q "$name"; then
    echo "Policy $name already exists — skipping"
  else
    aws iam create-policy \
      --policy-name "$name" \
      --policy-document "file://${file}" \
      --description "GPU MLOps Platform: $name"
    echo "Created policy: $name"
  fi
}

# -----------------------------------------------------------------------
# Helper: create IRSA role bound to a specific K8s service account
# -----------------------------------------------------------------------
create_irsa_role() {
  local role_name="$1"
  local namespace="$2"
  local sa_name="$3"
  local policy_arn="$4"

  TRUST_POLICY=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "arn:aws:iam::${ACCOUNT_ID}:oidc-provider/${OIDC_ID}" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "${OIDC_ID}:sub": "system:serviceaccount:${namespace}:${sa_name}",
        "${OIDC_ID}:aud": "sts.amazonaws.com"
      }
    }
  }]
}
EOF
)

  if aws iam get-role --role-name "$role_name" --query "Role.RoleName" --output text 2>/dev/null | grep -q "$role_name"; then
    echo "Role $role_name already exists — updating trust policy"
    aws iam update-assume-role-policy \
      --role-name "$role_name" \
      --policy-document "$TRUST_POLICY"
  else
    aws iam create-role \
      --role-name "$role_name" \
      --assume-role-policy-document "$TRUST_POLICY" \
      --description "IRSA role for $sa_name in $namespace"
    echo "Created role: $role_name"
  fi

  aws iam attach-role-policy \
    --role-name "$role_name" \
    --policy-arn "$policy_arn"
  echo "Attached $policy_arn to $role_name"
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# -----------------------------------------------------------------------
# 1. ML Platform pod role (S3, Secrets Manager, ECR, CloudWatch, SSM)
# -----------------------------------------------------------------------
create_policy "MLPlatformPodPolicy" "${SCRIPT_DIR}/ml-platform-pod-policy.json"
create_irsa_role \
  "MLPlatformPodRole-${CLUSTER_NAME}" \
  "ml-platform" \
  "ml-platform-sa" \
  "arn:aws:iam::${ACCOUNT_ID}:policy/MLPlatformPodPolicy"

# Annotate the K8s ServiceAccount
kubectl annotate serviceaccount ml-platform-sa \
  -n ml-platform \
  "eks.amazonaws.com/role-arn=arn:aws:iam::${ACCOUNT_ID}:role/MLPlatformPodRole-${CLUSTER_NAME}" \
  --overwrite

# -----------------------------------------------------------------------
# 2. External Secrets Operator role
# -----------------------------------------------------------------------
create_policy "ESOPolicy" "${SCRIPT_DIR}/external-secrets-operator-policy.json"
create_irsa_role \
  "ESORole-${CLUSTER_NAME}" \
  "external-secrets" \
  "external-secrets-sa" \
  "arn:aws:iam::${ACCOUNT_ID}:policy/ESOPolicy"

kubectl annotate serviceaccount external-secrets-sa \
  -n external-secrets \
  "eks.amazonaws.com/role-arn=arn:aws:iam::${ACCOUNT_ID}:role/ESORole-${CLUSTER_NAME}" \
  --overwrite

# -----------------------------------------------------------------------
# 3. Karpenter controller role
# -----------------------------------------------------------------------
create_policy "KarpenterControllerPolicy" "${SCRIPT_DIR}/karpenter-controller-policy.json"
create_irsa_role \
  "KarpenterControllerRole-${CLUSTER_NAME}" \
  "karpenter" \
  "karpenter" \
  "arn:aws:iam::${ACCOUNT_ID}:policy/KarpenterControllerPolicy"

kubectl annotate serviceaccount karpenter \
  -n karpenter \
  "eks.amazonaws.com/role-arn=arn:aws:iam::${ACCOUNT_ID}:role/KarpenterControllerRole-${CLUSTER_NAME}" \
  --overwrite

# -----------------------------------------------------------------------
# 4. Velero backup role
# -----------------------------------------------------------------------
create_policy "VeleroPolicy" "${SCRIPT_DIR}/velero-policy.json" 2>/dev/null || true
if [[ -f "${SCRIPT_DIR}/velero-policy.json" ]]; then
  create_irsa_role \
    "VeleroRole-${CLUSTER_NAME}" \
    "velero" \
    "velero" \
    "arn:aws:iam::${ACCOUNT_ID}:policy/VeleroPolicy"
fi

echo ""
echo "==> IRSA setup complete. Verify with:"
echo "    kubectl describe sa -n ml-platform ml-platform-sa"
echo "    kubectl describe sa -n external-secrets external-secrets-sa"
echo "    kubectl describe sa -n karpenter karpenter"
