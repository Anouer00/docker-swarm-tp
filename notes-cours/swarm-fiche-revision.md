# Mes notes sur Docker Swarm

*(Anouer OUERGHI – M2 IW – cours « Clusteurisation de conteneurs »)*

## Pourquoi un cluster ?
Un seul serveur ne suffit pas dès qu'on veut de la haute disponibilité et pouvoir monter en charge. Il faut répartir les conteneurs sur plusieurs machines. Swarm, c'est la solution d'orchestration intégrée à Docker : plus simple que Kubernetes, donc plus rapide à prendre en main, avec moins de fonctionnalités.

## Managers et workers
- Le **manager** garde l'état voulu du cluster, décide où lancer les conteneurs (scheduling) et expose l'API. Les managers se mettent d'accord entre eux avec **Raft**.
- Le **worker** exécute les tâches et rapporte leur état. Il ne décide de rien.
- Par défaut, un manager fait aussi worker.

Le **quorum** est la majorité des managers : `N/2 + 1`. C'est pour ça qu'on prend un nombre impair.

| Managers | Quorum | Pannes tolérées |
|---|---|---|
| 1 | 1 | 0 |
| 3 | 2 | 1 |
| 5 | 3 | 2 |
| 7 | 4 | 3 |

Si on perd le quorum, le cluster passe en lecture seule : les applications déjà lancées continuent, mais on ne peut plus rien créer ni modifier.

## Service, tâche, conteneur
Je retiens l'image du cours : le service est le plan, la tâche est l'ordre de mission donné à un nœud, et le conteneur est le travail réellement fait. Si un conteneur plante, la tâche échoue et le manager en recrée une pour revenir à l'état voulu. Deux modes : *replicated* (N copies) et *global* (une par nœud, pratique pour la supervision ou les logs).

## Créer un cluster
1. `docker swarm init --advertise-addr <IP>` sur le premier nœud
2. `docker swarm join-token worker` (ou `manager`) pour avoir la commande
3. Coller cette commande sur chaque nouveau nœud

Les jetons sont des secrets. On peut les renouveler avec `--rotate`, les nœuds déjà dans le cluster ne sont pas touchés. Un nœud est `Active`, `Pause` ou `Drain`.

## Déployer
- **À la main** : `docker service create --name web --replicas 5 -p 8080:80 nginx:alpine`, puis `docker service scale` et `docker service ps`. Bien pour tester.
- **Avec un fichier** (stack) : un `docker-compose.yml` avec une section `deploy`, déployé via `docker stack deploy -c docker-compose.yml app`. C'est ce qu'on utilise dès que l'appli a plusieurs services. À noter : `build` est ignoré en Swarm.
- Attention : supprimer une stack supprime tous ses services.

## Mise à jour sans coupure (rolling update)
On règle `--update-parallelism` (combien de tâches à la fois), `--update-delay` (pause entre deux lots) et ce qui se passe en cas d'échec (continuer, mettre en pause ou rollback). Ça réduit l'interruption mais ne la supprime pas forcément : ça dépend aussi du nombre de réplicas.

## Réseau
- **Overlay** : un réseau virtuel entre plusieurs machines, via VXLAN (UDP 4789). Pas chiffré par défaut, il faut activer IPsec si les données sont sensibles.
- **Routing mesh** : un port publié est ouvert sur tous les nœuds, et la requête est envoyée vers un conteneur qui tourne, même sur une autre machine.
- Équilibrage interne : **VIP** (par défaut, une IP virtuelle pour le service) ou **DNSRR** (le DNS donne toutes les IP et le client choisit).

## Secrets
Les secrets Docker sont chiffrés dans le journal Raft, envoyés seulement aux nœuds qui en ont besoin, et montés en mémoire (tmpfs) dans `/run/secrets/`. Beaucoup mieux que de mettre un mot de passe dans une variable d'environnement.

## Test de résilience vu dans le cours
Cluster de 3 nœuds, service nginx à 5 réplicas. On arrête Docker sur un worker avec `systemctl stop docker` : les tâches de ce nœud passent en `Shutdown/Failed`, et le manager en recrée ailleurs pour retrouver les 5 réplicas. (Je l'ai refait sur mon cluster au TP2 en éteignant DOCKER2 : la tâche est repartie sur DOCKER3.)
Au TP4 j'ai fait pareil avec un **manager** (3 managers) : le cluster reste administrable avec 2 managers sur 3, le nœud arrêté passe `Down/Unreachable`, ses tâches sans contrainte sont recréées ailleurs, et Swarm ne rééquilibre pas quand le nœud revient. À noter aussi : un `docker swarm join` raté peut laisser un nœud fantôme (`Unknown`) à supprimer avec `docker node rm --force`, et un clone de VM avec une horloge décalée ne peut pas rejoindre le cluster (certificat « pas encore valide »).

Au TP5 : mise à jour progressive de `tp3_vote` avec `docker service update` (`--update-parallelism 1`, `--update-delay 10s`, `--update-monitor 30s`, `--update-failure-action rollback`, `--update-order stop-first`), puis `docker service rollback`. Une image construite sur un nœud n'existe que sur ce nœud : sans registre, il faut la distribuer avant (`docker save` / `scp` / `docker load`). `service update` et `service rollback` changent le service dans le cluster mais pas le fichier Compose, qui peut donc diverger ; les tâches recréées ne reviennent pas forcément sur le même nœud.

Au TP6 : les **secrets** (`docker secret create`, `--secret`, `secrets:` + `external: true` dans le Compose). Un secret est montable dans les conteneurs autorisés sous forme de fichier (`/run/secrets/<nom>`), n'apparaît pas dans la spécification du service (contrairement à une variable d'environnement, visible dans `docker service inspect`) et est chiffré dans le Raft ; `docker secret inspect` ne montre que des métadonnées. Pour PostgreSQL, `POSTGRES_PASSWORD_FILE` ne sert qu'à initialiser une base vide : sur un volume déjà initialisé, il faut garder la même valeur (ou faire `ALTER ROLE`). Un secret est immuable (rotation = nouveau secret) et ne protège pas contre root sur le nœud.

## À retenir
Managers = cerveau + Raft, workers = exécution, quorum indispensable, service = état voulu, routing mesh, overlay, rolling update, secrets, et les stacks pour tout ce qui est multi-services.
