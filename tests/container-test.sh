#!/usr/bin/env bash
# Runs inside a clean ubuntu:24.04 container (as root) to prove a fresh install works.
# Used by .github/workflows/ci.yml:  docker run --rm -v "$PWD:/src:ro" ubuntu:24.04 bash /src/tests/container-test.sh
set -euxo pipefail

apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq sudo git curl ca-certificates lsb-release >/dev/null

# A normal user with sudo, like a fresh WSL install.
useradd -m -s /bin/bash analyst
echo 'analyst ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/analyst
cp -r /src /home/analyst/analyst-dev-box
chown -R analyst: /home/analyst/analyst-dev-box

su - analyst -c 'bash ~/analyst-dev-box/tests/as-user.sh'
