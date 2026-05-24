#!/usr/bin/env bash
set -euo pipefail
sudo apt update
sudo apt install -y git curl wget unzip jq vim htop net-tools python3 python3-pip python3-venv make tree ca-certificates gnupg lsb-release apt-transport-https software-properties-common sysstat
