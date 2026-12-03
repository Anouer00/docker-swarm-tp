. /mnt/lib.sh
sh "docker service inspect tp3_db --format '{{json .Spec.TaskTemplate.ContainerSpec.Env}}'"
sh "docker service inspect tp3_db | grep -n -B1 -A6 '\"Env\"'"
r docker stack services tp3
r docker service ps tp3_db
r docker volume ls --filter name=tp3
sh "docker exec \$(docker ps -q -f name=tp3_db) psql -U postgres -c 'select vote, count(*) as nb from votes group by vote order by vote'"
