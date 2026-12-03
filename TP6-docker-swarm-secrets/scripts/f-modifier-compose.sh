# VI. Modification du compose (sauvegarde avant, puis edition)
. /mnt/lib.sh
F=/opt/tp3-swarm/compose.yml
[ -f $F.avant-tp6 ] || cp $F $F.avant-tp6
r ls -l /opt/tp3-swarm
grep -q POSTGRES_PASSWORD_FILE $F || {
 perl -0pi -e 's{POSTGRES_PASSWORD: "postgres"}{POSTGRES_PASSWORD_FILE: /run/secrets/tp6_db_password}' $F
 perl -0pi -e 's{(    volumes:\n      - db-data:/var/lib/postgresql/data\n)}{    secrets:\n      - tp6_db_password\n$1}' $F
 printf '\nsecrets:\n  tp6_db_password:\n    external: true\n' >> $F
}
echo; echo '$ diff -u compose.yml.avant-tp6 compose.yml'
diff -u $F.avant-tp6 $F | tail -n +3
