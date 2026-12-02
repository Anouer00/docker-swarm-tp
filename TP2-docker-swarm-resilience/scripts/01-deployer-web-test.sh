. "$(dirname "$0")/lib.sh"
r docker service create --name web-test --replicas 2 --publish published=8080,target=80 nginx:alpine
wait_conv 2
r docker service ls
r docker service ps web-test
