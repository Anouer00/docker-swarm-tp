. /mnt/lib.sh
r docker stack deploy -c /mnt/s.yml tp4
for i in $(seq 1 40); do [ "$(docker stack services tp4 --format '{{.Replicas}}' | tr '\n' ' ')" = "4/4 1/1 " ] || [ "$(docker stack services tp4 --format '{{.Replicas}}' | tr '\n' ' ')" = "1/1 4/4 " ] && break; sleep 4; done
r docker stack services tp4
