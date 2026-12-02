. "$(dirname "$0")/lib.sh"
r docker service scale web-test=3
wait_conv 3
r docker service ls
r docker service ps web-test
