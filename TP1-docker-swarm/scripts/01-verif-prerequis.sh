#!/usr/bin/env bash
# TP1 Swarm - Étape 1 : critères de passage réseau/prérequis (lecture seule)
# Usage : sudo ./01-verif-prerequis.sh
fail=0
ok(){ printf '[ OK ] %s\n' "$1"; }
ko(){ printf '[FAIL] %s\n' "$1"; fail=1; }

. /etc/os-release
[[ "${VERSION_ID:-}" == "12" ]] && ok "Debian 12 ($VERSION_CODENAME)" || ko "OS inattendu : ${PRETTY_NAME:-?}"
[[ "$(dpkg --print-architecture)" == "amd64" ]] && ok "Architecture amd64" || ko "Architecture $(dpkg --print-architecture)"
ip=$(ip -o -4 addr show scope global | awk '{print $4}' | head -1)
[[ "$ip" == 192.168.100.* ]] && ok "IP $ip dans 192.168.100.0/24" || ko "IP hors réseau du TP : ${ip:-aucune}"
ip route | grep -q '^default' && ok "Route par défaut : $(ip route | awk '/^default/{print $3; exit}')" || ko "Pas de route par défaut"
ping -c1 -W2 1.1.1.1 >/dev/null 2>&1 && ok "Internet (ping 1.1.1.1)" || ko "Pas d'accès Internet par IP"
getent hosts download.docker.com >/dev/null && ok "DNS : download.docker.com résolu" || ko "DNS KO"
curl -fsSI https://download.docker.com/linux/debian/gpg >/dev/null 2>&1 && ok "Accès au dépôt Docker (HTTPS)" || ko "Dépôt Docker inaccessible"
for h in DOCKER1 DOCKER2 DOCKER3; do
  getent hosts "$h" >/dev/null && ping -c1 -W2 "$h" >/dev/null 2>&1 && ok "Joignable : $h" || ko "Injoignable : $h (VM éteinte ? /etc/hosts ?)"
done
# Ports Swarm : si un pare-feu est actif, 2377/tcp, 7946/tcp+udp, 4789/udp doivent passer
if command -v ufw >/dev/null && ufw status | grep -q active; then ko "ufw actif : ouvrir 2377/tcp 7946/tcp+udp 4789/udp"; else ok "Pas de pare-feu ufw actif"; fi
if command -v nft >/dev/null && [[ -n "$(nft list ruleset 2>/dev/null)" ]]; then echo "[WARN] règles nftables présentes : vérifier les ports Swarm"; fi
exit $fail
