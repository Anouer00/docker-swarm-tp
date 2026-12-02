#!/usr/bin/env bash
# TP1 Swarm - Étape 0 : nom d'hôte + IP statique + /etc/hosts (Debian 12, ifupdown)
# Usage : sudo ./00-reseau-hostname.sh DOCKER1 192.168.100.3
# Variables optionnelles : GW (défaut 192.168.100.2 = passerelle NAT VMware ; VirtualBox NAT Network = 192.168.100.1)
#                          DNS (défaut = GW)
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "À lancer en root (sudo)."; exit 1; }
[[ $# -eq 2 ]] || { echo "Usage: $0 <HOSTNAME> <IP>"; exit 1; }
HOST="$1"; IP="$2"; GW="${GW:-192.168.100.2}"; DNS="${DNS:-$GW}"
[[ "$IP" =~ ^192\.168\.100\.(3|4|5)$ ]] || { echo "IP attendue : 192.168.100.3/.4/.5 (inventaire du TP)."; exit 1; }

IFACE=$(ip -o -4 route show to default | awk '{print $5; exit}')
[[ -n "${IFACE:-}" ]] || IFACE=$(ip -o link show | awk -F': ' '$2!="lo"{print $2; exit}')
echo ">> Interface : $IFACE | $HOST | $IP/24 | gw $GW | dns $DNS"

cp -a /etc/network/interfaces "/etc/network/interfaces.bak.$(date +%s)"
cat > /etc/network/interfaces <<EOT
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

auto $IFACE
iface $IFACE inet static
    address $IP/24
    gateway $GW
EOT

# DNS (pas de resolvconf sur Debian minimal)
if [[ -L /etc/resolv.conf ]]; then rm -f /etc/resolv.conf; fi
printf 'nameserver %s\nnameserver 1.1.1.1\n' "$DNS" > /etc/resolv.conf

hostnamectl set-hostname "$HOST"
sed -i '/# swarm-lab/d;/^127\.0\.1\.1/d' /etc/hosts
cat >> /etc/hosts <<EOT
127.0.1.1 $HOST # swarm-lab
192.168.100.3 DOCKER1 # swarm-lab
192.168.100.4 DOCKER2 # swarm-lab
192.168.100.5 DOCKER3 # swarm-lab
EOT

echo ">> Application du réseau (la session SSH peut se couper si l'IP change)..."
systemctl restart networking || echo "Redémarrez la VM : reboot"
ip -4 addr show "$IFACE" | grep inet
