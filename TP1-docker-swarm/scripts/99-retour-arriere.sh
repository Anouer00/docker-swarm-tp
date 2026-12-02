#!/usr/bin/env bash
# Retour arrière LOGICIEL (alternative légère au snapshot) : quitte le swarm.
# Sur un worker : docker swarm leave ; sur le manager : docker swarm leave --force
set -euo pipefail
if [[ "$(hostname)" == "DOCKER1" ]]; then docker swarm leave --force; else docker swarm leave; fi
[[ "${1:-}" == "--purge" ]] && { apt-get purge -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; rm -rf /var/lib/docker /var/lib/containerd; }
echo "Fait. (Pour tout supprimer : $0 --purge)"
