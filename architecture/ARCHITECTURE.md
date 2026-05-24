# Architecture

```text
Developer Laptop / MobaXterm
        |
        | SSH
        v
AWS Ubuntu EC2 Bastion / Admin Host
        |
        | kubectl / helm / eksctl / terraform
        v
Amazon EKS Cluster
        |
        +-- CPU Node Group
        |     +-- Argo CD
        |     +-- Prometheus
        |     +-- Grafana
        |     +-- Inference API
        |
        +-- GPU Node Group
              +-- NVIDIA Driver
              +-- NVIDIA Device Plugin
              +-- DCGM Exporter
              +-- ML Training Jobs
              +-- GPU Inference Pods

GitHub
  |
  +-- GitHub Actions CI/CD
  +-- Docker Build/Test
  +-- Security Scan
  +-- GitOps Manifests

Argo CD
  |
  +-- Syncs Kubernetes manifests from GitHub to EKS
```

## Key Components

- **AWS EC2 Ubuntu Admin Host:** Used to run Docker, kubectl, helm, eksctl, and terraform.
- **Amazon EKS:** Managed Kubernetes control plane.
- **GPU Node Group:** Runs GPU workloads using NVIDIA device plugin.
- **Docker:** Packages training and inference workloads.
- **GitHub Actions:** Builds and tests containers.
- **Argo CD:** GitOps continuous deployment.
- **Prometheus/Grafana:** Metrics and dashboards.
- **DCGM Exporter:** GPU telemetry exporter.
- **RBAC/NetworkPolicy:** Kubernetes security controls.
