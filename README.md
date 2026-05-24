# GPU MLOps DevOps Platform

A hands-on DevOps/MLOps portfolio project for building, deploying, monitoring, troubleshooting, and securing GPU-based deep learning workloads on AWS using Ubuntu, Docker, Kubernetes/EKS, GitOps, CI/CD, Prometheus, Grafana, and NVIDIA GPU tooling.

## What This Project Demonstrates

- GPU-enabled Linux administration
- Dockerized ML training and inference workloads
- Kubernetes GPU scheduling with NVIDIA device plugin
- EKS-ready cloud architecture
- GitOps deployment with Argo CD
- CI/CD with GitHub Actions
- Prometheus/Grafana observability
- GPU monitoring with NVIDIA DCGM Exporter
- Security controls: RBAC, NetworkPolicy, Secrets, image scanning
- Incident response runbooks for GPU, Kubernetes, Docker, networking, CPU, disk, and service failures

## Repository Structure

```text
.
├── architecture/
├── docs/
├── docker/
│   ├── inference-api/
│   └── training-app/
├── gitops/
│   └── argocd-apps/
├── infrastructure/
│   └── terraform-eks/
├── k8s/
│   ├── apps/
│   ├── gpu/
│   ├── monitoring/
│   ├── namespaces/
│   └── security/
├── runbooks/
├── scripts/
├── tests/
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

git clone https://github.com/YOUR_USERNAME/gpu-mlops-devops-platform.git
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
