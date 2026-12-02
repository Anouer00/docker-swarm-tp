. "$(dirname "$0")/lib.sh"
r mkdir -p /opt/tp3-swarm
r cp "$(dirname "$0")/../compose.yml" /opt/tp3-swarm/compose.yml
cd /opt/tp3-swarm
r docker node update --label-add tp3.db=true DOCKER1
r docker node inspect DOCKER1 --format '{{json .Spec.Labels}}'
r docker version --format 'Client {{.Client.Version}} / Serveur {{.Server.Version}}'
r docker compose version
echo; echo '$ docker compose config --quiet && echo "compose.yml valide"'
docker compose config --quiet && echo "compose.yml valide"
r ls -l /opt/tp3-swarm
