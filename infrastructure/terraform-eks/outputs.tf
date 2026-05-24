output "cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "EKS API server endpoint"
  value       = module.eks.cluster_endpoint
}

output "cluster_oidc_issuer_url" {
  description = "OIDC issuer URL for IRSA"
  value       = module.eks.cluster_oidc_issuer_url
}

output "oidc_provider_arn" {
  description = "OIDC provider ARN for IRSA role trust policies"
  value       = module.eks.oidc_provider_arn
}

output "artifact_bucket" {
  description = "S3 bucket for ML artifacts"
  value       = aws_s3_bucket.mlops_artifacts.bucket
}

output "velero_bucket" {
  description = "S3 bucket for Velero backups"
  value       = aws_s3_bucket.velero_backups.bucket
}

output "ecr_training_app" {
  description = "ECR repository URI for training app"
  value       = aws_ecr_repository.training_app.repository_url
}

output "ecr_inference_api" {
  description = "ECR repository URI for inference API"
  value       = aws_ecr_repository.inference_api.repository_url
}

output "irsa_ml_platform_role_arn" {
  description = "IRSA role ARN for ML platform pods"
  value       = module.irsa_ml_platform.iam_role_arn
}

output "irsa_eso_role_arn" {
  description = "IRSA role ARN for External Secrets Operator"
  value       = module.irsa_eso.iam_role_arn
}

output "irsa_karpenter_role_arn" {
  description = "IRSA role ARN for Karpenter controller"
  value       = module.irsa_karpenter.iam_role_arn
}

output "irsa_velero_role_arn" {
  description = "IRSA role ARN for Velero"
  value       = module.irsa_velero.iam_role_arn
}

output "karpenter_interruption_queue" {
  description = "SQS queue URL for Karpenter spot interruption handling"
  value       = aws_sqs_queue.karpenter_interruption.url
}

output "configure_kubectl" {
  description = "Run this to update kubeconfig"
  value       = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.aws_region}"
}
