#!/usr/bin/env bash
# TP1 Swarm - Étape 5 : validation de l'état initial (À LANCER SUR DOCKER1)
# Génère un compte rendu sans jeton : /root/tp1-swarm-validation.txt
[[ "$(hostname)" == "DOCKER1" ]] || { echo "À lancer sur DOCKER1."; exit 1; }
OUT=/root/tp1-swarm-validation.txt
{
echo "== Validation TP1 Swarm - $(date -Is) =="
echo; echo "-- docker info (extrait Swarm)"
docker info 2>/dev/null | sed -n '/^ Swarm:/,/^ Runtimes:/p' | grep -Ei 'Swarm|NodeID|Is Manager|ClusterID|Managers|Nodes' 
echo; echo "-- docker node ls"; docker node ls
echo; echo "-- Services déployés (attendu : aucun)"; docker service ls
echo; echo "== Contrôles =="
st=$(docker info --format '{{.Swarm.LocalNodeState}}'); n=$(docker node ls -q | wc -l)
m=$(docker node ls --filter role=manager -q | wc -l); r=$(docker node ls --format '{{.Status}} {{.Availability}}' | grep -c '^Ready Active$')
s=$(docker service ls -q | wc -l)
chk(){ [[ "$2" == "$3" ]] && echo "[ OK ] $1 = $2" || echo "[FAIL] $1 = $2 (attendu $3)"; }
chk "Etat Swarm" "$st" active; chk "Nombre de noeuds" "$n" 3; chk "Managers" "$m" 1
chk "Noeuds Ready/Active" "$r" 3; chk "Services deployes" "$s" 0
echo "Leader : $(docker node ls --format '{{.Hostname}} {{.ManagerStatus}}' | awk '$2=="Leader"{print $1}')"
echo "Versions Engine : $(docker node ls --format '{{.Hostname}}={{.EngineVersion}}' | tr '\n' ' ')"
} | tee "$OUT"
echo; echo "Compte rendu enregistré dans $OUT (aucun jeton inclus)."
