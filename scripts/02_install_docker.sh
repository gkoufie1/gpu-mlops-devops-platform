#!/usr/bin/env bash
set -euo pipefail
sudo apt update
sudo apt install -y docker.io
sudo systemctl enable docker
sudo systemctl start docker
sudo usermod -aG docker "$USER"
echo "Docker installed. Log out and back in for group permissions to apply."
