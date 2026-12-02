. /mnt/lib.sh
r docker node ps DOCKER1
r docker stats --no-stream
for ip in 4 5 6; do r ssh root@192.168.100.$ip "docker stats --no-stream"; done
