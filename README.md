# GPU MLOps DevOps Platform

A hands-on DevOps/MLOps portfolio project for building, deploying, monitoring, troubleshooting, and securing GPU-based deep learning workloads on AWS using Ubuntu, Docker, Kubernetes/EKS, GitOps, CI/CD, Prometheus, Grafana, and NVIDIA GPU tooling.

## What This Project Demonstrates

- GPU-enabled Linux administration
- Dockerized ML training and inference workloads
- Kubernetes GPU scheduling with the NVIDIA device plugin, on separate CPU/GPU node groups
- EKS cluster provisioned with Terraform, bootstrapped via eksctl
- GitOps deployment with Argo CD (including progressive delivery via Argo Rollouts)
- Node autoscaling with Karpenter (separate CPU and GPU NodePools)
- CI/CD with GitHub Actions
- Prometheus/Grafana observability, GPU telemetry via NVIDIA DCGM Exporter, SLO-based alerting rules
- Disaster recovery with Velero (scheduled backups + restore runbook)
- Policy enforcement with OPA/Conftest (deny `:latest` tags, deny privileged containers, require resource limits) and OPA Gatekeeper admission control
- Runtime security with Falco, plus RBAC, NetworkPolicy, Pod Security Standards, and External Secrets Operator for AWS Secrets Manager
- MLflow for experiment tracking
- 13 incident runbooks covering GPU, Kubernetes, Docker, networking, autoscaling, secrets drift, and disaster recovery scenarios

## Key Design Decisions

| Decision | Reason |
|---|---|
| Separate CPU and GPU Karpenter NodePools | GPU nodes are expensive — only provision them for workloads that request `nvidia.com/gpu`, let CPU-only workloads (Argo CD, Prometheus, Grafana) scale on cheaper nodes |
| Policy checks via Conftest in CI, Gatekeeper at admission | Catch bad manifests (`:latest` tags, missing resource limits, privileged containers) before they merge, then enforce the same rules again at the cluster boundary as defense in depth |
| External Secrets Operator over plain Kubernetes Secrets | Secrets live in AWS Secrets Manager, not in Git or etcd in plaintext |
| Argo Rollouts instead of a plain Deployment for inference | Enables canary/progressive rollout with a documented rollback runbook, rather than an instant full replace |
| Velero scheduled backups | Cluster state and PVs are recoverable without re-running every manifest by hand |

## Repository Structure

```text
.
├── architecture/         # ARCHITECTURE.md — component diagram
├── docs/                 # Step-by-step guide, incident report template
├── docker/
│   ├── inference-api/    # FastAPI-style inference service
│   └── training-app/     # Training job container
├── gitops/
│   └── argocd-apps/      # Argo CD Application manifests
├── infrastructure/
│   ├── terraform-eks/    # EKS cluster (Terraform + eksctl bootstrap)
│   └── iam/              # IRSA policies: External Secrets, Karpenter, Velero
├── k8s/
│   ├── apps/             # Training job, inference deployment/service
│   ├── autoscaling/      # Karpenter NodePools (CPU/GPU), HPA, VPA, PDB
│   ├── dr/               # Velero backup schedule + restore
│   ├── gpu/              # NVIDIA device plugin, GPU test pod
│   ├── ha/               # Topology spread constraints
│   ├── mlops/            # Argo Rollouts, MLflow
│   ├── monitoring/       # DCGM exporter, Grafana dashboards, SLO rules
│   ├── namespaces/
│   ├── secrets/          # External Secrets Operator + AWS SecretStore
│   └── security/         # Falco, Gatekeeper, NetworkPolicy, RBAC, PSS
├── ci/conftest/          # OPA policy checks run in CI
├── runbooks/             # 13 incident runbooks
├── scripts/              # Setup + health-check scripts (01-07)
├── tests/                # Inference contract test
└── .github/workflows/
```

## Recommended Learning Path

1. Start with an AWS Ubuntu EC2 instance.
2. Install Linux, Docker, Kubernetes tools, AWS CLI, kubectl, eksctl, and Helm.
3. Run the local Docker training and inference applications.
4. Create or connect to an EKS cluster.
5. Add GPU node group support.
6. Install NVIDIA device plugin and DCGM Exporter.
7. Deploy training and inference workloads.
8. Add Prometheus/Grafana monitoring.
9. Add GitHub Actions CI/CD.
10. Add Argo CD GitOps.
11. Run incidents and document troubleshooting.

## Quick Start on Ubuntu EC2

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y git curl wget unzip jq vim htop net-tools python3 python3-pip python3-venv make

git clone https://github.com/gkoufie1/gpu-mlops-devops-platform.git
cd gpu-mlops-devops-platform
chmod +x scripts/*.sh
./scripts/01_install_base_tools.sh
./scripts/02_install_docker.sh
./scripts/03_install_k8s_tools.sh
```

## Local Docker Demo

Build training app:

```bash
cd docker/training-app
docker build -t ml-training-demo:local .
docker run --rm ml-training-demo:local
```

Build inference API:

```bash
cd ../inference-api
docker build -t ml-inference-api:local .
docker run -p 8000:8000 ml-inference-api:local
curl http://localhost:8000/health
```

## Kubernetes Demo

```bash
kubectl apply -f k8s/namespaces/ml-platform.yaml
kubectl apply -f k8s/apps/training/training-job.yaml
kubectl apply -f k8s/apps/inference/inference-deployment.yaml
kubectl apply -f k8s/apps/inference/inference-service.yaml
```

## GPU Workload Scheduling Example

```yaml
resources:
  limits:
    nvidia.com/gpu: 1
```

## Portfolio Deliverables

Add screenshots to `screenshots/`:

- EC2 setup
- Docker build success
- Kubernetes pods running
- GPU node status
- Prometheus targets
- Grafana dashboard
- Argo CD application synced
- GitHub Actions pipeline success
- Incident RCA examples

## Disclaimer

GPU instances and EKS can generate AWS charges. Use small instances for testing and destroy resources when done.
