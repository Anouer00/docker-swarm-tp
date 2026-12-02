# DOCKER2..5 : serveur SSH, acces root par cle uniquement (pas de mot de passe root)
set -e
. /mnt/lib.sh
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq openssh-server >/dev/null
mkdir -p /root/.ssh && chmod 700 /root/.ssh
cp /mnt/kid.pub /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys
mkdir -p /etc/ssh/sshd_config.d
printf 'PermitRootLogin prohibit-password\nPasswordAuthentication no\n' > /etc/ssh/sshd_config.d/tp5.conf
systemctl enable --now ssh
systemctl restart ssh
r systemctl is-active ssh
r hostname
