. /mnt/lib.sh
N=$(docker service ps tp3_db --filter desired-state=running --format '{{.Node}}')
C="docker ps -q -f name=tp3_db"
echo "Tache tp3_db sur : $N"
echo; echo "\$ docker exec <ID_CONTENEUR> ls -l /run/secrets/   (contenu du secret volontairement non affiche)"
onnode $N "docker exec \$($C) ls -l /run/secrets/"
sh "docker service inspect tp3_db --format '{{json .Spec.TaskTemplate.ContainerSpec.Env}}'"
sh "docker service inspect tp3_db --format '{{json .Spec.TaskTemplate.ContainerSpec.Secrets}}'"
r docker secret ls
sh "docker exec \$(docker ps -q -f name=tp3_db) psql -U postgres -c 'select vote, count(*) as nb from votes group by vote order by vote'"
sh "docker service logs tp3_worker --tail 4 2>&1 | cut -c1-110"
sh "docker service logs tp3_db --tail 3 2>&1 | cut -c1-110"
