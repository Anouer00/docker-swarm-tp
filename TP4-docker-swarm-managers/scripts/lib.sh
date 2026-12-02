r(){ echo; echo "\$ $*"; "$@"; }
perso(){
  H="$1"; IP="$2"; GW=192.168.100.1
  IFACE=$(ip -o link show | awk -F': ' '$2!="lo"{print $2; exit}')
  hostnamectl set-hostname "$H"
  rm -f /etc/machine-id /var/lib/dbus/machine-id
  systemd-machine-id-setup
  rm -f /etc/ssh/ssh_host_*; dpkg-reconfigure -f noninteractive openssh-server >/dev/null 2>&1
  cat > /etc/network/interfaces <<EOT
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

auto $IFACE
iface $IFACE inet static
    address $IP/24
    gateway $GW
EOT
  printf 'nameserver %s\nnameserver 1.1.1.1\n' "$GW" > /etc/resolv.conf
  sed -i '/# swarm-lab/d;/^127\.0\.1\.1/d' /etc/hosts
  cat >> /etc/hosts <<EOT
127.0.1.1 $H # swarm-lab
192.168.100.3 DOCKER1 # swarm-lab
192.168.100.4 DOCKER2 # swarm-lab
192.168.100.5 DOCKER3 # swarm-lab
192.168.100.6 DOCKER4 # swarm-lab
192.168.100.7 DOCKER5 # swarm-lab
EOT
  systemctl restart networking
  echo; echo "--- contrôle ---"
  hostnamectl --static; cat /etc/machine-id; ip -br address; ip route
}
