. "$(dirname "$0")/lib.sh"
r docker service scale web-test=1
wait_conv 1
sleep 5
r docker service ls
r docker service ps web-test
