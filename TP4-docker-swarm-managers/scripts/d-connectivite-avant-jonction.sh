. /mnt/lib.sh
echo "=== TP4 : connectivité avant jonction ==="
r hostname
r ip -br address
r ip route
for ip in 192.168.100.3 192.168.100.4 192.168.100.5 192.168.100.6 192.168.100.7; do ping -c 2 -W 2 $ip >/dev/null && echo "ping $ip OK" || echo "ping $ip KO"; done
for p in 2377 7946; do perl -MIO::Socket::INET -e 'exit(IO::Socket::INET->new(PeerAddr=>"192.168.100.3:$ARGV[0]",Timeout=>3)?0:1)' $p && echo "TCP $p vers DOCKER1 (192.168.100.3) : ouvert" || echo "TCP $p vers DOCKER1 : FERME"; done
r date
r getent hosts deb.debian.org
r docker info --format 'Swarm: {{.Swarm.LocalNodeState}}'
