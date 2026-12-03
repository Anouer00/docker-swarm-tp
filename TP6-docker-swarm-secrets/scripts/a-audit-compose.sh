# I. Audit de la configuration existante (le fichier est long : affichage en deux ecrans)
. /mnt/lib.sh
F=/opt/tp3-swarm/compose.yml
echo; echo "\$ cat $F   (lignes 1 a 36)"; sed -n 1,36p $F
echo; read -r -p "[Entree pour la suite] " _
clear
echo "\$ cat $F   (lignes 37 a la fin)"; sed -n '37,$p' $F
