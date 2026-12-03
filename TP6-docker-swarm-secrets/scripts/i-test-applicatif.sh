. /mnt/lib.sh
r curl -s -o /dev/null -w "vote   : HTTP %{http_code}\n" http://192.168.100.3:8080
r curl -s -o /dev/null -w "result : HTTP %{http_code}\n" http://192.168.100.3:8081
echo; echo '$ curl -s -o /dev/null -d vote=b http://192.168.100.3:8080/   (nouveau votant, sans cookie)'
curl -s -o /dev/null -d vote=b http://192.168.100.3:8080/
sleep 6
sh "docker exec \$(docker ps -q -f name=tp3_db) psql -U postgres -c 'select vote, count(*) as nb from votes group by vote order by vote'"
