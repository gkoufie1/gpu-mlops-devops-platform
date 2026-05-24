terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws        = { source = "hashicorp/aws",       version = "~> 5.0" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 2.27" }
    helm       = { source = "hashicorp/helm",       version = "~> 2.13" }
    tls        = { source = "hashicorp/tls",        version = "~> 4.0" }
  }
}

provider "aws" { region = var.aws_region }

data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

data "aws_caller_identity" "current" {}

# -----------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "${var.cluster_name}-vpc"
  cidr = var.vpc_cidr

  azs             = slice(data.aws_availability_zones.available.names, 0, 3)
  private_subnets = [for i, az in slice(data.aws_availability_zones.available.names, 0, 3) : cidrsubnet(var.vpc_cidr, 4, i)]
  public_subnets  = [for i, az in slice(data.aws_availability_zones.available.names, 0, 3) : cidrsubnet(var.vpc_cidr, 4, i + 4)]

  enable_nat_gateway     = true
  single_nat_gateway     = var.single_nat_gateway
  enable_dns_hostnames   = true
  enable_dns_support     = true

  public_subnet_tags = {
    "kubernetes.io/role/elb"                        = 1
    "kubernetes.io/cluster/${var.cluster_name}"     = "shared"
    "karpenter.sh/discovery"                        = var.cluster_name
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb"               = 1
    "kubernetes.io/cluster/${var.cluster_name}"     = "shared"
    "karpenter.sh/discovery"                        = var.cluster_name
  }

  tags = var.tags
}

# -----------------------------------------------------------------------
# EKS Cluster
# -----------------------------------------------------------------------
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version

  vpc_id                         = module.vpc.vpc_id
  subnet_ids                     = module.vpc.private_subnet_ids
  cluster_endpoint_public_access = true

  cluster_addons = {
    coredns                = { most_recent = true }
    kube-proxy             = { most_recent = true }
    vpc-cni                = { most_recent = true }
    aws-ebs-csi-driver     = { most_recent = true }
    aws-efs-csi-driver     = { most_recent = true }
  }

  # IRSA enabled by default in module v20+
  enable_irsa = true

  eks_managed_node_groups = {
    cpu_system = {
      name            = "cpu-system"
      instance_types  = ["t3.medium", "t3a.medium"]
      capacity_type   = "ON_DEMAND"
      min_size        = 1
      max_size        = 3
      desired_size    = 2
      disk_size       = 30

      labels = { role = "system" }
      taints = []

      update_config = { max_unavailable_percentage = 33 }
    }

    cpu_workers_spot = {
      name           = "cpu-workers-spot"
      instance_types = ["t3.large", "t3a.large", "t3.xlarge", "m5.large", "m5a.large"]
      capacity_type  = "SPOT"
      min_size       = 0
      max_size       = 10
      desired_size   = 0
      disk_size      = 30

      labels = { role = "worker", "spot" = "true" }
    }

    # Uncomment when GPU workloads are needed — generates AWS charges.
    # gpu_workers = {
    #   name           = "gpu-workers"
    #   instance_types = ["g4dn.xlarge", "g5.xlarge"]
    #   capacity_type  = "SPOT"
    #   ami_type       = "AL2_x86_64_GPU"
    #   min_size       = 0
    #   max_size       = 4
    #   desired_size   = 0
    #   disk_size      = 100
    #
    #   labels = { role = "gpu-worker", accelerator = "nvidia" }
    #   taints = [{
    #     key    = "nvidia.com/gpu"
    #     value  = "true"
    #     effect = "NO_SCHEDULE"
    #   }]
    # }
  }

  tags = merge(var.tags, {
    "karpenter.sh/discovery" = var.cluster_name
  })
}

# -----------------------------------------------------------------------
# IRSA — ML Platform pods (S3, Secrets Manager, ECR, CloudWatch, SSM)
# -----------------------------------------------------------------------
module "irsa_ml_platform" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "MLPlatformPodRole-${var.cluster_name}"

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["ml-platform:ml-platform-sa"]
    }
  }

  role_policy_arns = {
    custom = aws_iam_policy.ml_platform_pod.arn
  }
}

resource "aws_iam_policy" "ml_platform_pod" {
  name        = "MLPlatformPodPolicy-${var.cluster_name}"
  description = "Allow ML platform pods to access S3 artifacts, Secrets Manager, ECR, CloudWatch"
  policy      = file("${path.module}/../iam/ml-platform-pod-policy.json")
}

# -----------------------------------------------------------------------
# IRSA — External Secrets Operator
# -----------------------------------------------------------------------
module "irsa_eso" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "ESORole-${var.cluster_name}"

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["external-secrets:external-secrets-sa"]
    }
  }

  role_policy_arns = {
    custom = aws_iam_policy.eso.arn
  }
}

resource "aws_iam_policy" "eso" {
  name        = "ESOPolicy-${var.cluster_name}"
  description = "Allow External Secrets Operator to read from Secrets Manager and SSM"
  policy      = file("${path.module}/../iam/external-secrets-operator-policy.json")
}

# -----------------------------------------------------------------------
# IRSA — Karpenter controller
# -----------------------------------------------------------------------
module "irsa_karpenter" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "KarpenterControllerRole-${var.cluster_name}"

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["karpenter:karpenter"]
    }
  }

  role_policy_arns = {
    custom = aws_iam_policy.karpenter.arn
  }
}

resource "aws_iam_policy" "karpenter" {
  name        = "KarpenterControllerPolicy-${var.cluster_name}"
  description = "Karpenter controller permissions for node lifecycle management"
  policy      = file("${path.module}/../iam/karpenter-controller-policy.json")
}

# -----------------------------------------------------------------------
# IRSA — Velero backup
# -----------------------------------------------------------------------
module "irsa_velero" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "VeleroRole-${var.cluster_name}"

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["velero:velero"]
    }
  }

  role_policy_arns = {
    custom = aws_iam_policy.velero.arn
  }
}

resource "aws_iam_policy" "velero" {
  name        = "VeleroPolicy-${var.cluster_name}"
  description = "Velero backup/restore permissions (EC2 snapshots + S3)"
  policy      = file("${path.module}/../iam/velero-policy.json")
}

# -----------------------------------------------------------------------
# S3 — ML artifacts bucket
# -----------------------------------------------------------------------
resource "aws_s3_bucket" "mlops_artifacts" {
  bucket_prefix = "gpu-mlops-artifacts-"
  tags          = var.tags
}

resource "aws_s3_bucket_versioning" "mlops_artifacts" {
  bucket = aws_s3_bucket.mlops_artifacts.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "mlops_artifacts" {
  bucket = aws_s3_bucket.mlops_artifacts.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "mlops_artifacts" {
  bucket                  = aws_s3_bucket.mlops_artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# S3 — Velero backup bucket
resource "aws_s3_bucket" "velero_backups" {
  bucket_prefix = "gpu-mlops-velero-"
  tags          = var.tags
}

resource "aws_s3_bucket_versioning" "velero_backups" {
  bucket = aws_s3_bucket.velero_backups.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "velero_backups" {
  bucket = aws_s3_bucket.velero_backups.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "velero_backups" {
  bucket                  = aws_s3_bucket.velero_backups.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# -----------------------------------------------------------------------
# ECR repositories
# -----------------------------------------------------------------------
resource "aws_ecr_repository" "training_app" {
  name                 = "gpu-mlops/training-app"
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration { scan_on_push = true }
  tags = var.tags
}

resource "aws_ecr_repository" "inference_api" {
  name                 = "gpu-mlops/inference-api"
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration { scan_on_push = true }
  tags = var.tags
}

resource "aws_ecr_lifecycle_policy" "training_app" {
  repository = aws_ecr_repository.training_app.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 10 tagged images"
      selection = {
        tagStatus   = "tagged"
        tagPrefixList = ["v"]
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }, {
      rulePriority = 2
      description  = "Expire untagged after 7 days"
      selection = {
        tagStatus  = "untagged"
        countType  = "sinceImagePushed"
        countUnit  = "days"
        countNumber = 7
      }
      action = { type = "expire" }
    }]
  })
}

resource "aws_ecr_lifecycle_policy" "inference_api" {
  repository = aws_ecr_repository.inference_api.name
  policy     = aws_ecr_lifecycle_policy.training_app.policy
}

# -----------------------------------------------------------------------
# Karpenter SQS interruption queue (spot + scheduled interruptions)
# -----------------------------------------------------------------------
resource "aws_sqs_queue" "karpenter_interruption" {
  name                      = "Karpenter-${var.cluster_name}"
  message_retention_seconds = 300
  tags                      = var.tags
}

resource "aws_sqs_queue_policy" "karpenter_interruption" {
  queue_url = aws_sqs_queue.karpenter_interruption.url
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = ["events.amazonaws.com", "sqs.amazonaws.com"] }
      Action    = "sqs:SendMessage"
      Resource  = aws_sqs_queue.karpenter_interruption.arn
    }]
  })
}

resource "aws_cloudwatch_event_rule" "karpenter_spot_interruption" {
  name        = "KarpenterSpotInterruption-${var.cluster_name}"
  description = "Spot instance interruption notices for Karpenter"
  event_pattern = jsonencode({
    source      = ["aws.ec2"]
    detail-type = ["EC2 Spot Instance Interruption Warning"]
  })
}

resource "aws_cloudwatch_event_target" "karpenter_spot_interruption" {
  rule      = aws_cloudwatch_event_rule.karpenter_spot_interruption.name
  target_id = "KarpenterSQS"
  arn       = aws_sqs_queue.karpenter_interruption.arn
}
