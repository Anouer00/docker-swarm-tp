. "$(dirname "$0")/lib.sh"
r docker service inspect --format '{{json .Spec.Mode}}' web-test
r docker service inspect --format '{{json .Endpoint.Spec.Ports}}' web-test
r curl -I http://192.168.100.3:8080
