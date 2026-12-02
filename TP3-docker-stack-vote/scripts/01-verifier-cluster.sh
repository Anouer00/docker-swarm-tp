. "$(dirname "$0")/lib.sh"
r docker info --format '{{.Swarm.LocalNodeState}}'
r docker node ls
r docker service ls
r docker stack ls
echo; echo "\$ ss -ltn | grep -E ':(8080|8081) '   (rien = ports libres)"
ss -ltn | grep -E ':(8080|8081) ' || echo "ports 8080 et 8081 libres"
