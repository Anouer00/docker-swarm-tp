# IV. Service de test avec le secret
. /mnt/lib.sh
r docker service create --name tp6_secret_test --secret tp6_db_password alpine:latest sh -c 'sleep 3600'
for i in $(seq 1 30); do [ "$(docker service ps tp6_secret_test --filter desired-state=running --format '{{.CurrentState}}' | cut -c1-7)" = "Running" ] && break; sleep 2; done
r docker service ps tp6_secret_test
N=$(docker service ps tp6_secret_test --filter desired-state=running --format '{{.Node}}')
echo; echo "Tache hebergee par : $N"
sh "ssh root@$(nodeip $N) docker ps --filter name=tp6_secret_test"
C="docker ps -q -f name=tp6_secret_test"
echo; echo "\$ docker exec <ID_CONTENEUR> ls -l /run/secrets/   (sur $N)"
onnode $N "docker exec \$($C) ls -l /run/secrets/"
echo; echo "\$ docker exec <ID_CONTENEUR> cat /run/secrets/tp6_db_password   (mot de passe de LABO)"
onnode $N "docker exec \$($C) cat /run/secrets/tp6_db_password"; echo
echo; echo "\$ docker exec <ID_CONTENEUR> wc -c /run/secrets/tp6_db_password"
onnode $N "docker exec \$($C) wc -c /run/secrets/tp6_db_password"
echo; echo "--- le secret n'est pas dans la ligne de commande du service ---"
sh "docker service inspect tp6_secret_test --format 'Args={{json .Spec.TaskTemplate.ContainerSpec.Args}} Secrets={{json .Spec.TaskTemplate.ContainerSpec.Secrets}}'"
