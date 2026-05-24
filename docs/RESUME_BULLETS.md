# Resume Bullets

Use these after completing the project. Substitute actual metrics from your screenshots.

---

## Infrastructure & Cloud

- Architected and deployed a production-grade GPU MLOps platform on AWS EKS using Terraform (terraform-aws-modules/eks) with multi-AZ managed node groups, spot instance strategy, and automated remote state in S3 + DynamoDB.
- Implemented IRSA (IAM Roles for Service Accounts) to enforce least-privilege AWS permissions at the pod level for ML workloads, External Secrets Operator, Karpenter, and Velero — eliminating long-lived credentials from all containers.
- Provisioned ECR repositories with IMMUTABLE image tags and automated lifecycle policies to enforce image hygiene across training and inference workloads.

## Kubernetes & Platform Engineering

- Deployed Karpenter with CPU and GPU NodePools (spot-first, multi-family instance diversification) achieving node provisioning in <90 seconds and GPU node scale-to-zero when idle, reducing GPU compute costs by eliminating idle capacity.
- Configured multi-window HPA (CPU + memory) with asymmetric scale-up/scale-down stabilization for the inference API, scaling from 2 to 10 replicas under load without service disruption.
- Applied topology spread constraints across 3 Availability Zones and pod anti-affinity rules to the inference API, ensuring the service survives a full AZ failure.
- Implemented PodDisruptionBudgets and VPA (Recommendation mode) for right-sizing guidance without disrupting production workloads.

## Security & IAM

- Designed a layered security posture: Kubernetes Pod Security Standards (restricted enforcement on ml-platform), OPA Gatekeeper admission constraints, Falco runtime threat detection, and default-deny NetworkPolicy with selective allow rules.
- Implemented External Secrets Operator with AWS Secrets Manager ClusterSecretStore — all application secrets are synced into K8s Secrets automatically, with 1-hour TTL refresh and zero hardcoded credentials in any manifest.
- Applied IMDSv2-only configuration (httpPutResponseHopLimit=1) on all Karpenter-provisioned nodes to block SSRF attacks against the EC2 metadata service.

## CI/CD & Supply Chain Security

- Built a 7-stage GitHub Actions pipeline: unit tests → OPA/conftest policy gate → Docker build (Buildx cache) → Trivy HIGH/CRITICAL scan with SARIF upload to GitHub Security tab → SBOM generation (Syft/CycloneDX) → ECR push → Cosign keyless image signing + SBOM attestation.
- Authored 4 OPA/conftest policies enforcing no-latest-tag, resource limits on all workloads, no privileged containers, and restricted image registry allowlists — running as a hard gate before any image reaches ECR.

## MLOps

- Deployed MLflow Tracking Server on Kubernetes with S3 artifact storage (IRSA-authenticated), SQLite backend on gp3 PVC, and integrated model registry — training jobs register models automatically with accuracy quality gates (fail job if accuracy < 0.85).
- Implemented Argo Rollouts canary deployment for the inference API: 10% → 30% → 60% → 100% progressive traffic shift with automated Prometheus-driven AnalysisRuns gating on success rate ≥99% and P99 latency ≤500ms.
- Integrated DVC for ML pipeline reproducibility with params.yaml-driven hyperparameter tracking and S3 remote for model artifact versioning.

## Observability & SRE

- Defined inference API SLOs (99.5% availability / P99 ≤500ms) with multi-window error budget burn rate alerting (fast-burn: 14.4x / slow-burn: 6x) following Google SRE book methodology.
- Authored PrometheusRule alerting covering GPU temperature, GPU memory utilization, GPU underutilization, inference error rate, P99 latency, training job failures, node disk pressure, and Karpenter provisioning failures — routed to Slack (severity-tiered) and PagerDuty (SLO breaches).
- Built two Grafana dashboards: GPU Metrics (DCGM — utilization, memory, temperature, power draw) and ML Platform Overview (RPS, latency percentiles, error budget burn).

## Disaster Recovery & Reliability

- Implemented Velero with daily + weekly backup schedules covering ml-platform, monitoring, external-secrets, and argocd namespaces, with S3 versioning and 28-day retention — RTO target: <1 hour for full namespace restore.
- Authored 14 operational runbooks covering GPU incidents, Kubernetes failures, networking, secrets drift, Karpenter provisioning failures, MLflow outages, Velero restore, and Argo Rollouts rollback procedures.
