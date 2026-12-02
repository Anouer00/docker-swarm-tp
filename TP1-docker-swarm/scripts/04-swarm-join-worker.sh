#!/usr/bin/env bash
# TP1 Swarm - Étape 4 : joindre un worker (À LANCER SUR DOCKER2 puis DOCKER3)
# Usage : sudo ./04-swarm-join-worker.sh 'docker swarm join --token SWMTKN-... 192.168.100.3:2377'
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "À lancer en root (sudo)."; exit 1; }
[[ "$(hostname)" =~ ^DOCKER[23]$ ]] || { echo "Ne pas lancer sur le manager. Hostname : $(hostname)"; exit 1; }
CMD="${1:-}"
re='^docker swarm join --token (SWMTKN-[A-Za-z0-9-]+) (192\.168\.100\.3:2377)$'
[[ "$CMD" =~ $re ]] || { echo "Commande invalide (attendu : docker swarm join --token SWMTKN-... 192.168.100.3:2377)."; exit 1; }
TOKEN="${BASH_REMATCH[1]}"; MGR="${BASH_REMATCH[2]}"
[[ "$(docker info --format '{{.Swarm.LocalNodeState}}')" == "inactive" ]] || { echo "Ce nœud fait déjà partie d'un swarm."; exit 1; }
timeout 3 bash -c "</dev/tcp/192.168.100.3/2377" 2>/dev/null || { echo "Port 2377 de DOCKER1 injoignable."; exit 1; }
docker swarm join --token "$TOKEN" "$MGR"
