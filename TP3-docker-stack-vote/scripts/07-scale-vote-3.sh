. "$(dirname "$0")/lib.sh"
r docker service scale tp3_vote=3
wait_stack
r docker stack services tp3
r docker service ps tp3_vote
r curl -I --max-time 10 http://192.168.100.3:8080
