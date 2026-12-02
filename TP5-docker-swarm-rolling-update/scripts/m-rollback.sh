. /mnt/lib.sh
r docker service rollback tp3_vote
sleep 5
r docker service inspect tp3_vote --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}'
r docker service ps tp3_vote
echo; echo '$ curl -s http://192.168.100.3:8080 | grep -c "VERSION 2.0"'
curl -s --max-time 10 http://192.168.100.3:8080 | grep -c "VERSION 2.0"
