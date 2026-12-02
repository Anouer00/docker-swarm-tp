. /mnt/lib.sh
F=/opt/tp5-votingapp/source/vote/templates/index.html
r cat $F
echo; echo '--- reperage ---'
r grep -n 'content-container-center' $F
