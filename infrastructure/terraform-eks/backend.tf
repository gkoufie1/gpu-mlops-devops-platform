terraform {
  backend "s3" {
    bucket         = "gpu-mlops-tfstate"
    key            = "eks/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "gpu-mlops-tfstate-lock"
    encrypt        = true
  }
}
