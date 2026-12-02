r(){ echo; echo "\$ $*"; "$@"; }
wait_stack(){ for i in $(seq 1 60); do ok=1; n=0; for s in $(docker stack services tp3 --format "{{.Replicas}}" 2>/dev/null); do n=$((n+1)); [ "${s%%/*}" = "${s##*/}" ] || ok=0; done; [ "$n" -ge 5 ] && [ "$ok" = 1 ] && return 0; sleep 4; done; }
