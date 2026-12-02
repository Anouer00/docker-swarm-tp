. "$(dirname "$0")/lib.sh"
cd /opt/tp3-swarm
r docker stack deploy --compose-file compose.yml tp3
wait_stack
sleep 3
r docker stack services tp3
r docker stack ps tp3
