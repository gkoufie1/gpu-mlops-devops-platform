# Runbook: Karpenter Node Provisioning Stalled

## Symptoms
- Pods stuck in `Pending` state for >5 minutes with `Unschedulable` events
- Alert: `KarpenterNodeProvisioningStalled` fires
- `kubectl get nodes` shows no new nodes despite pending workloads

## Diagnosis

```bash
# Check pending pods and their scheduling failure reason
kubectl get pods --all-namespaces --field-selector=status.phase=Pending

# Describe a pending pod to see events
kubectl describe pod <pod-name> -n ml-platform

# Check Karpenter controller logs
kubectl logs -n karpenter -l app.kubernetes.io/name=karpenter -c controller --tail=100 -f

# Check NodePool status
kubectl get nodepools
kubectl describe nodepool cpu-workers
kubectl describe nodepool gpu-workers

# Check EC2NodeClass status
kubectl get ec2nodeclasses
kubectl describe ec2nodeclass default

# Check Karpenter metrics
kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090
# Query: karpenter_nodes_allocatable
```

## Common Root Causes and Fixes

### 1. EC2 Capacity Unavailable (spot interruption / AZ capacity)
```bash
# Check which instance types are being tried
kubectl logs -n karpenter -l app.kubernetes.io/name=karpenter | grep -i "insufficient capacity"

# Fix: Expand instance type diversity in NodePool requirements
kubectl edit nodepool cpu-workers
# Add more instance families: m6i, m6a, c6i, r6i
```

### 2. IAM Role / IRSA Not Configured
```bash
kubectl describe sa karpenter -n karpenter
# Look for: eks.amazonaws.com/role-arn annotation

# Re-run IRSA setup if missing
./infrastructure/iam/irsa-setup.sh
```

### 3. Subnet or Security Group Tags Missing
```bash
# Verify Karpenter discovery tags on subnets
aws ec2 describe-subnets \
  --filters "Name=tag:karpenter.sh/discovery,Values=gpu-mlops-devops-platform" \
  --query "Subnets[*].SubnetId"

# Verify on security groups
aws ec2 describe-security-groups \
  --filters "Name=tag:karpenter.sh/discovery,Values=gpu-mlops-devops-platform" \
  --query "SecurityGroups[*].GroupId"

# If missing — add tags (replace IDs with actual values)
aws ec2 create-tags \
  --resources subnet-XXXX \
  --tags Key=karpenter.sh/discovery,Value=gpu-mlops-devops-platform
```

### 4. EC2 Service Quota Exhausted
```bash
# Check vCPU quota for your instance families
aws service-quotas get-service-quota \
  --service-code ec2 \
  --quota-code L-1216C47A    # Running On-Demand Standard instances

# Request quota increase via AWS console or:
aws service-quotas request-service-quota-increase \
  --service-code ec2 \
  --quota-code L-34B43A08 \
  --desired-value 64
```

### 5. SQS Interruption Queue Misconfigured
```bash
kubectl logs -n karpenter -l app.kubernetes.io/name=karpenter | grep -i "sqs"

# Verify queue exists
aws sqs list-queues --queue-name-prefix Karpenter-

# Verify EventBridge rule
aws events list-rules --name-prefix KarpenterSpotInterruption
```

## Escalation
If provisioning is stalled >30 minutes and above steps are exhausted:
1. Scale a managed node group temporarily to unblock workloads
2. File AWS support case for EC2 capacity in the target AZ
3. Update NodePool to include additional AZs or instance families

## Recovery Validation
```bash
kubectl get nodes -w    # Watch new nodes join
kubectl get pods -n ml-platform    # Confirm pods schedule
```
