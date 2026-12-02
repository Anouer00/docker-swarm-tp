. "$(dirname "$0")/lib.sh"
r docker network ls --filter name=tp3
r docker network inspect tp3_frontend --format '{{.Name}} driver={{.Driver}} scope={{.Scope}} subnet={{range .IPAM.Config}}{{.Subnet}}{{end}}'
r docker network inspect tp3_backend --format '{{.Name}} driver={{.Driver}} scope={{.Scope}} subnet={{range .IPAM.Config}}{{.Subnet}}{{end}}'
r docker volume ls
r docker volume inspect tp3_db-data --format '{{.Name}} driver={{.Driver}} mountpoint={{.Mountpoint}}'
