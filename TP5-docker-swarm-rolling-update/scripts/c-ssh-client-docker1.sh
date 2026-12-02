# DOCKER1 : client SSH, git, cle du labo, test de connexion vers DOCKER2..5
. /mnt/lib.sh
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq openssh-client git >/dev/null
mkdir -p /root/.ssh && chmod 700 /root/.ssh
cp /mnt/kid.key /root/.ssh/id_ed25519 && chmod 600 /root/.ssh/id_ed25519
for ip in 4 5 6 7; do ssh-keyscan -H 192.168.100.$ip >> /root/.ssh/known_hosts 2>/dev/null; done
r git --version
for ip in 4 5 6 7; do r ssh root@192.168.100.$ip "hostname"; done
