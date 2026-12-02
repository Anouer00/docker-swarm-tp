. /mnt/lib.sh
r docker service inspect tp3_vote --format 'UpdateConfig={{json .Spec.UpdateConfig}}'
echo; echo '$ curl -s http://192.168.100.3:8080 | grep -n "VERSION 2.0"'
curl -s --max-time 10 http://192.168.100.3:8080 | grep -n "VERSION 2.0"
r curl -I --max-time 10 http://192.168.100.3:8080
