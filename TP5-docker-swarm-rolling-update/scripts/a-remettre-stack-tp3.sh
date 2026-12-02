# DOCKER1 : remet en place la stack tp3 du TP3 (retiree apres le TP4), avec 3 replicas pour tp3_vote
. /mnt/lib.sh
r mkdir -p /opt/tp3-swarm
r cp /mnt/compose.yml /opt/tp3-swarm/compose.yml
cd /opt/tp3-swarm
r docker node update --label-add tp3.db=true DOCKER1
r docker stack deploy --compose-file compose.yml tp3
wait_stack
r docker service scale tp3_vote=3
wait_stack
sleep 3
r docker stack services tp3
r docker service ps tp3_vote
