. "$(dirname "$0")/lib.sh"
r docker stack rm tp3
sleep 15
r docker stack ls
r docker service ls
r docker volume ls
r docker network ls --filter name=tp3
