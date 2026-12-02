#!/usr/bin/env bash
# TP1 Swarm - Étape 2 : Docker Engine + Compose (dépôt officiel, Debian 12 amd64). Idempotent.
# Usage : sudo ./02-installer-docker.sh   (sur DOCKER1, DOCKER2 et DOCKER3)
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "À lancer en root (sudo)."; exit 1; }
cat /etc/os-release | head -4; dpkg --print-architecture

apt-get update
apt-get install -y ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

. /etc/os-release
cat > /etc/apt/sources.list.d/docker.sources <<EOT
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: ${VERSION_CODENAME}
Components: stable
Architectures: amd64
Signed-By: /etc/apt/keyrings/docker.asc
EOT

apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

echo "=== Validation locale ==="
docker version
docker info | head -20
docker run --rm hello-world
docker compose version
systemctl is-active docker
