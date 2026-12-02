r(){ echo; echo "\$ $*"; "$@"; }
wait_conv(){ for i in $(seq 1 40); do s=$(docker service ls --format "{{.Replicas}}" 2>/dev/null | head -1); a=${s%%/*}; b=${s##*/}; [ -n "$s" ] && [ "$a" = "$b" ] && [ "$a" = "$1" ] && return 0; sleep 3; done; }
