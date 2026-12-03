. /mnt/lib.sh
r docker service rm tp6_secret_test
sleep 3
r docker service ls
echo; echo "--- V. preparation de la migration ---"
r docker volume inspect tp3_db-data
r docker service ps tp3_db
sh "docker service inspect tp3_db --format '{{json .Spec.TaskTemplate.ContainerSpec.Env}}'"
