. /mnt/lib.sh
echo; echo '$ docker service update (image 2.0, parallelism 1, delay 10s, monitor 30s, failure-action rollback, order stop-first) tp3_vote'
docker service update --image votingapp_vote:2.0 --update-parallelism 1 --update-delay 10s --update-monitor 30s --update-failure-action rollback --update-order stop-first tp3_vote
r docker service ps tp3_vote
r docker service inspect tp3_vote --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}'
