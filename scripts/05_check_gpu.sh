#!/usr/bin/env bash
set -euo pipefail
if command -v nvidia-smi >/dev/null 2>&1; then
  nvidia-smi
else
  echo "nvidia-smi not found. Use a GPU instance and install NVIDIA drivers or use an EKS GPU-optimized AMI."
fi
