# Sur DOCKER4/DOCKER5 : récupère le jeton auprès de DOCKER1 (t.sh) et rejoint le Swarm comme manager, sans afficher le jeton.
. /mnt/lib.sh
T=$(perl -MIO::Socket::INET -e '$s=IO::Socket::INET->new(PeerAddr=>"192.168.100.3:9999",Timeout=>15) or exit 1; $l=<$s>; print $l')
[ -n "$T" ] || { echo "Jeton non récupéré (t.sh lancé sur DOCKER1 ?)"; exit 1; }
echo "jeton récupéré (non affiché)"
echo '$ docker swarm join --token <JETON_MANAGER> 192.168.100.3:2377'
docker swarm join --token "$T" 192.168.100.3:2377
unset T
r docker info --format 'Swarm: {{.Swarm.LocalNodeState}} | manager: {{.Swarm.ControlAvailable}} | noeuds: {{.Swarm.Nodes}} | managers: {{.Swarm.Managers}}'
