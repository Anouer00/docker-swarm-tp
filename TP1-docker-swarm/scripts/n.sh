#!/usr/bin/env bash
# Wrapper VirtualBox : bash n.sh <1|2|3>  -> hostname + IP statique du noeud (passerelle NAT Network = .1)
set -euo pipefail
n="${1:?usage: n.sh 1|2|3}"
[[ "$n" =~ ^[123]$ ]] || { echo "numero 1, 2 ou 3"; exit 1; }
export GW="${GW:-192.168.100.1}"
cd "$(dirname "$0")"
bash ./00-reseau-hostname.sh "DOCKER$n" "192.168.100.$((n+2))"
# serveur : pas d'interface graphique
systemctl set-default multi-user.target >/dev/null 2>&1 || true
