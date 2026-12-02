. /mnt/lib.sh
r docker node ls
r docker service ps tp3_vote
r docker service inspect tp3_vote --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}'
r docker service inspect tp3_vote --format 'Replicas={{.Spec.Mode.Replicated.Replicas}} UpdateConfig={{json .Spec.UpdateConfig}} RollbackConfig={{json .Spec.RollbackConfig}}'
