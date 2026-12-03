# VII. Verification de syntaxe et deploiement
. /mnt/lib.sh
F=/opt/tp3-swarm/compose.yml
echo; echo '$ docker compose -f compose.yml config --quiet && echo "syntaxe OK"'
docker compose -f $F config --quiet && echo "syntaxe OK"
sh "docker compose -f $F config | grep -n -B2 -A3 'secrets'"
r docker stack deploy -c $F tp3
wait_stack
sleep 5
r docker stack services tp3
r docker service ps tp3_db
