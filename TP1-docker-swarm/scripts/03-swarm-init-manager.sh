#!/usr/bin/env bash
# TP1 Swarm - Étape 3 : initialiser le manager (À LANCER UNIQUEMENT SUR DOCKER1)
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "À lancer en root (sudo)."; exit 1; }
ADDR="${ADDR:-192.168.100.3}"
[[ "$(hostname)" == "DOCKER1" ]] || { echo "Ce script se lance sur DOCKER1 uniquement."; exit 1; }
state=$(docker info --format '{{.Swarm.LocalNodeState}}')
if [[ "$state" == "active" ]]; then
  echo "Swarm déjà actif sur ce nœud : init ignorée."
else
  docker swarm init --advertise-addr "$ADDR"
fi
echo "--- LocalNodeState (attendu : active)"; docker info --format '{{.Swarm.LocalNodeState}}'
docker node ls
cat <<'EOT'

Étape suivante : afficher la commande de jonction avec
  docker swarm join-token worker
et la coller sur DOCKER2 et DOCKER3 (via ./04-swarm-join-worker.sh).
Le jeton est un secret : ne pas le mettre dans un document, une capture ou un dépôt.
EOT
