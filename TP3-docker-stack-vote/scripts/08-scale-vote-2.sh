. "$(dirname "$0")/lib.sh"
r docker service scale tp3_vote=2
sleep 10
r docker service ps tp3_vote --filter desired-state=running
r docker stack services tp3
