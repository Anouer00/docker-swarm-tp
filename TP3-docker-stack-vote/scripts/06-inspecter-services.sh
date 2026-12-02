. "$(dirname "$0")/lib.sh"
for s in vote worker db; do
  echo; echo "\$ docker service inspect --pretty tp3_$s  (extrait)"
  docker service inspect --pretty tp3_$s | grep -E '^Name|Mode|Replicas|Networks|Placement|Constraints|Target|Source|PublishedPort|Image|Ports|Protocol'
done
