r(){ echo; echo "\$ $*"; "$@"; }
wait_stack(){ for i in $(seq 1 90); do ok=1; n=0; for s in $(docker stack services tp3 --format "{{.Replicas}}" 2>/dev/null); do n=$((n+1)); [ "${s%%/*}" = "${s##*/}" ] || ok=0; done; [ "$n" -ge 5 ] && [ "$ok" = 1 ] && return 0; sleep 4; done; }
sh(){ echo; echo "\$ $*"; bash -c "$*"; }
nodeip(){ case "$1" in DOCKER1) echo 192.168.100.3;; DOCKER2) echo 192.168.100.4;; DOCKER3) echo 192.168.100.5;; DOCKER4) echo 192.168.100.6;; DOCKER5) echo 192.168.100.7;; esac; }
# commande docker sur le noeud qui heberge la tache d'un service
onnode(){ n=$1; shift; if [ "$n" = "$(hostname)" ]; then bash -c "$*"; else ssh root@"$(nodeip "$n")" "$*"; fi; }
