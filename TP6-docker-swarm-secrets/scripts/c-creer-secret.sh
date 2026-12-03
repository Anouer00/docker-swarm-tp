# II + III. Decouverte et creation du secret
. /mnt/lib.sh
sh "docker info --format '{{.Swarm.LocalNodeState}}'"
r docker secret ls
umask 077
echo; echo "\$ umask 077; printf '%s' '<mot de passe de labo>' > /root/tp6_db_password.txt; chmod 600 /root/tp6_db_password.txt"
printf '%s' 'postgres' > /root/tp6_db_password.txt
chmod 600 /root/tp6_db_password.txt
r ls -l /root/tp6_db_password.txt
r docker secret create tp6_db_password /root/tp6_db_password.txt
r docker secret ls
r docker secret inspect tp6_db_password
r shred -u /root/tp6_db_password.txt
sh "ls -l /root/tp6_db_password.txt 2>&1"
