# Step-by-Step Guide: GPU MLOps DevOps Platform

This guide assumes you are using an AWS Ubuntu EC2 instance and SSH from MobaXterm.

## Phase 1: AWS Ubuntu EC2 Setup

Recommended EC2 instance for the starter phase:

- Ubuntu 22.04 LTS or Ubuntu 24.04 LTS
- t3.medium for non-GPU prep work
- g4dn.xlarge or g5.xlarge for GPU testing
- 30GB+ gp3 disk

Security group inbound rules:

| Port | Purpose |
|---|---|
| 22 | SSH |
| 80 | HTTP |
| 443 | HTTPS |
| 3000 | Grafana |
| 8000 | Inference API demo |
| 9090 | Prometheus |

SSH from MobaXterm:

```bash
ssh -i your-key.pem ubuntu@YOUR_EC2_PUBLIC_IP
```

Update system:

```bash
sudo apt update && sudo apt upgrade -y
```

Install base tools:

```bash
sudo apt install -y git curl wget unzip jq vim htop net-tools python3 python3-pip python3-venv make tree
```

## Phase 2: Clone Repository

```bash
git clone https://github.com/YOUR_USERNAME/gpu-mlops-devops-platform.git
cd gpu-mlops-devops-platform
chmod +x scripts/*.sh
```

## Phase 3: Install Tools

```bash
./scripts/01_install_base_tools.sh
./scripts/02_install_docker.sh
./scripts/03_install_k8s_tools.sh
./scripts/04_install_aws_tools.sh
```

Validate:

```bash
docker --version
kubectl version --client
helm version
aws --version
eksctl version
```

## Phase 4: Run Local Docker Training App

```bash
cd docker/training-app
docker build -t ml-training-demo:local .
docker run --rm ml-training-demo:local
```

Expected result: training logs complete successfully.

## Phase 5: Run Local Inference API

```bash
cd ../inference-api
docker build -t ml-inference-api:local .
docker run -d --name inference-api -p 8000:8000 ml-inference-api:local
curl http://localhost:8000/health
curl -X POST http://localhost:8000/predict -H 'Content-Type: application/json' -d '{"features":[1,2,3,4]}'
```

Clean up:

```bash
docker rm -f inference-api
```

## Phase 6: Create EKS Cluster

Option A: eksctl quick cluster:

```bash
eksctl create cluster -f infrastructure/terraform-eks/eksctl-cluster.yaml
```

Option B: Terraform template:

```bash
cd infrastructure/terraform-eks
terraform init
terraform plan
terraform apply
```

## Phase 7: Add GPU Support

For GPU nodes, use an AWS GPU instance type such as:

- g4dn.xlarge
- g5.xlarge
- p3.2xlarge

Install NVIDIA device plugin:

```bash
kubectl apply -f k8s/gpu/nvidia-device-plugin.yaml
```

Validate GPU resources:

```bash
kubectl get nodes
kubectl describe node | grep -i nvidia.com/gpu -A 5
```

Run GPU validation pod:

```bash
kubectl apply -f k8s/gpu/gpu-test-pod.yaml
kubectl logs gpu-test -n ml-platform
```

## Phase 8: Deploy Training Job

```bash
kubectl apply -f k8s/namespaces/ml-platform.yaml
kubectl apply -f k8s/apps/training/training-job.yaml
kubectl get jobs -n ml-platform
kubectl logs job/ml-training-job -n ml-platform
```

## Phase 9: Deploy Inference API

```bash
kubectl apply -f k8s/apps/inference/inference-deployment.yaml
kubectl apply -f k8s/apps/inference/inference-service.yaml
kubectl get pods,svc -n ml-platform
```

Port-forward for testing:

```bash
kubectl port-forward svc/ml-inference-api 8000:80 -n ml-platform
curl http://localhost:8000/health
```

## Phase 10: Monitoring

Install Prometheus stack using Helm:

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
kubectl create namespace monitoring
helm install kube-prometheus-stack prometheus-community/kube-prometheus-stack -n monitoring
```

Install DCGM Exporter for GPU metrics:

```bash
kubectl apply -f k8s/monitoring/dcgm-exporter.yaml
```

Access Grafana:

```bash
kubectl port-forward svc/kube-prometheus-stack-grafana 3000:80 -n monitoring
```

## Phase 11: GitOps with Argo CD

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl apply -f gitops/argocd-apps/ml-platform-app.yaml
```

Access Argo CD:

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

## Phase 12: CI/CD Hardening

The GitHub Actions pipeline at `.github/workflows/docker-ci.yml` is a 7-stage production pipeline:

1. Python unit + contract tests
2. OPA/conftest Kubernetes manifest policy gate
3. Docker Buildx build with layer caching
4. Trivy image scan — HIGH/CRITICAL vulnerabilities fail the build; SARIF uploaded to GitHub Security tab
5. Syft SBOM generation (CycloneDX format)
6. ECR push + Cosign keyless image signing (OIDC, main branch only)
7. Argo CD sync trigger

Required GitHub Secrets:

| Secret | Value |
|---|---|
| `AWS_ACCOUNT_ID` | Your AWS account ID |
| `AWS_DEPLOY_ROLE_ARN` | IAM role ARN for OIDC deploy (create via Terraform or AWS console) |
| `ARGOCD_SERVER` | Argo CD server hostname |
| `ARGOCD_AUTH_TOKEN` | Argo CD API token |

Run conftest policies locally:

```bash
conftest test k8s/**/*.yaml --policy ci/conftest/ --output table
```

## Phase 13: Security Hardening

Apply Pod Security Standards (namespace labels):

```bash
kubectl apply -f k8s/security/pod-security-standards.yaml
```

Apply RBAC (IRSA ServiceAccount + role bindings):

```bash
kubectl apply -f k8s/security/rbac.yaml
```

Apply default-deny NetworkPolicy:

```bash
kubectl apply -f k8s/security/network-policy.yaml
```

Install OPA Gatekeeper:

```bash
helm repo add gatekeeper https://open-policy-agent.github.io/gatekeeper/charts
helm install gatekeeper gatekeeper/gatekeeper -n gatekeeper-system --create-namespace
kubectl apply -f k8s/security/gatekeeper-constraints.yaml
```

Install Falco runtime threat detection:

```bash
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm install falco falcosecurity/falco \
  --namespace falco --create-namespace \
  -f k8s/security/falco-values.yaml
```

## Phase 14: Secrets Management

Set up IRSA roles first:

```bash
export CLUSTER_NAME=gpu-mlops-devops-platform
export AWS_REGION=us-east-1
./infrastructure/iam/irsa-setup.sh
```

Install External Secrets Operator:

```bash
helm repo add external-secrets https://charts.external-secrets.io
helm repo update
helm install external-secrets external-secrets/external-secrets \
  --namespace external-secrets --create-namespace \
  --set serviceAccount.name=external-secrets-sa \
  --set installCRDs=true
```

Apply SecretStore and ExternalSecret manifests:

```bash
kubectl apply -f k8s/secrets/secretstore-aws.yaml
kubectl apply -f k8s/secrets/externalsecret-inference.yaml
kubectl get externalsecret -n ml-platform    # STATUS: SecretSynced
```

## Phase 15: MLOps — MLflow + Canary Deployments

Deploy MLflow Tracking Server:

```bash
kubectl apply -f k8s/mlops/mlflow-pvc.yaml
kubectl apply -f k8s/mlops/mlflow-deployment.yaml
kubectl apply -f k8s/mlops/mlflow-service.yaml
kubectl rollout status deployment mlflow-tracking -n ml-platform

# Access UI
kubectl port-forward svc/mlflow-tracking 5000:5000 -n ml-platform
```

Install Argo Rollouts:

```bash
kubectl create namespace argo-rollouts
kubectl apply -n argo-rollouts \
  -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml
```

Deploy canary inference rollout:

```bash
kubectl delete deployment ml-inference-api -n ml-platform    # Remove plain Deployment first
kubectl apply -f k8s/mlops/argo-rollout-inference.yaml
kubectl argo rollouts get rollout ml-inference-api -n ml-platform --watch
```

## Phase 16: Autoscaling and Cost Controls

Install Karpenter:

```bash
helm repo add karpenter https://charts.karpenter.sh/
helm install karpenter karpenter/karpenter \
  --namespace karpenter --create-namespace \
  --set settings.clusterName=gpu-mlops-devops-platform \
  --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=<KARPENTER_IRSA_ARN>
```

Apply NodePools and EC2NodeClass:

```bash
kubectl apply -f k8s/autoscaling/karpenter-ec2nodeclass.yaml
kubectl apply -f k8s/autoscaling/karpenter-nodepool-cpu.yaml
# kubectl apply -f k8s/autoscaling/karpenter-nodepool-gpu.yaml  # when GPU workloads needed
```

Apply HPA, VPA, PDB:

```bash
kubectl apply -f k8s/autoscaling/hpa-inference.yaml
kubectl apply -f k8s/autoscaling/vpa-training.yaml
kubectl apply -f k8s/autoscaling/pdb-inference.yaml
```

## Phase 17: Observability — Alerting and SLOs

Apply PrometheusRules and Alertmanager config:

```bash
kubectl apply -f k8s/monitoring/prometheus-rules.yaml
kubectl apply -f k8s/monitoring/slo-prometheusrule.yaml

# Create Slack webhook secret first
kubectl create secret generic alertmanager-slack-webhook \
  -n monitoring \
  --from-literal=webhook-url='https://hooks.slack.com/services/YOUR/WEBHOOK/URL'

kubectl apply -f k8s/monitoring/alertmanager-config.yaml
```

Load Grafana dashboards:

```bash
kubectl create configmap gpu-mlops-grafana-dashboards \
  --from-file=gpu-metrics.json=k8s/monitoring/grafana-dashboard-gpu.json \
  --from-file=ml-platform.json=k8s/monitoring/grafana-dashboard-ml-platform.json \
  -n monitoring --dry-run=client -o yaml | kubectl apply -f -
```

## Phase 18: Disaster Recovery

Install Velero:

```bash
./k8s/dr/velero-install.sh
kubectl apply -f k8s/dr/velero-backup-schedule.yaml
```

Validate backup:

```bash
velero backup create test-backup --include-namespaces ml-platform --wait
velero backup describe test-backup --details
```

Restore test (on a separate cluster or namespace):

```bash
velero restore create test-restore --from-backup test-backup --wait
velero restore describe test-restore
```

## Phase 19: Incident Practice

Use runbooks under `runbooks/`:

| Runbook | Scenario |
|---|---|
| `GPU_UNDERUTILIZATION.md` | GPU idle, wasted spend |
| `GPU_MEMORY_EXHAUSTION.md` | OOM-kill risk |
| `KUBERNETES_CRASHLOOPBACKOFF.md` | Pod restart loop |
| `DOCKER_BUILD_FAILURE.md` | CI image build fails |
| `NODE_DISK_PRESSURE.md` | Node eviction risk |
| `NETWORK_DNS_FAILURE.md` | DNS resolution broken |
| `SSH_ACCESS_FAILURE.md` | Cannot SSH to EC2 |
| `HIGH_CPU.md` | Node CPU saturation |
| `BROKEN_SERVICE.md` | Service returns errors |
| `KARPENTER_PROVISIONING.md` | Nodes not scaling |
| `EXTERNAL_SECRETS_DRIFT.md` | Secrets not syncing |
| `MLFLOW_TRACKING_FAILURE.md` | MLflow server down |
| `VELERO_RESTORE.md` | Namespace/data recovery |
| `ARGO_ROLLOUTS_ROLLBACK.md` | Canary rollback |

## Phase 20: Clean Up

Destroy EKS cluster (eksctl):

```bash
eksctl delete cluster --name gpu-mlops-devops-platform --region us-east-1
```

Destroy all Terraform resources:

```bash
cd infrastructure/terraform-eks
terraform destroy
```

Delete S3 state bucket (do this last):

```bash
cd infrastructure/terraform-eks/bootstrap
terraform destroy
```
