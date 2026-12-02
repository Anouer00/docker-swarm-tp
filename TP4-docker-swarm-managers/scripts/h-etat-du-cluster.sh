. /mnt/lib.sh
r docker node ls
r docker service ls
r docker service ps tp4_web
r docker service ps tp4_cache
echo; echo '$ docker info (extrait)'; docker info | grep -E 'Swarm|Is Manager|Managers|Nodes|Node Address|Raft|Heartbeat'
