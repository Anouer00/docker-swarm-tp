# Fiche de révision – Docker Swarm (cours « Clusteurisation de conteneurs »)

## Pourquoi orchestrer ?
Un hôte unique ne suffit pas pour la haute disponibilité, la tolérance aux pannes et la montée en charge → on répartit les conteneurs sur plusieurs machines. Swarm = orchestrateur **natif** de Docker Engine, plus simple que Kubernetes (moins de fonctionnalités, mais prise en main rapide).

## Architecture
- **Manager** : état désiré, planification (scheduling), API Swarm, consensus **Raft**.
- **Worker** : exécute les tâches, remonte leur état, ne décide rien.
- Par défaut un manager est aussi worker (on peut le réserver à l'orchestration en prod).
- **Quorum** = ⌊N/2⌋ + 1 managers disponibles. Nombre impair recommandé.

| Managers | Quorum | Pannes tolérées |
|---|---|---|
| 1 | 1 | 0 |
| 3 | 2 | 1 |
| 5 | 3 | 2 |
| 7 | 4 | 3 |

Perte de quorum → cluster en lecture seule : les tâches existantes tournent, mais on ne peut plus créer/modifier de services ni ajouter de nœuds.

## Service, tâche, conteneur
- **Service** = état désiré (image, ports, réseaux, réplicas, politiques). Modes : *replicated* (N instances) ou *global* (1 par nœud).
- **Tâche** = ordre d'exécution sur un nœud ; cycle de vie unidirectionnel. Si elle échoue, le manager en crée une nouvelle.
- **Conteneur** = le processus réel.

## Mise en place
1. `docker swarm init --advertise-addr <IP>` (Root CA, réseau `ingress`, Leader Raft)
2. `docker swarm join-token worker|manager` → commande de jointure
3. Coller la commande sur le nœud à ajouter
- Jetons worker/manager = secrets ; rotation possible (`--rotate`), les nœuds déjà membres restent.
- Disponibilité d'un nœud : `Active`, `Pause`, `Drain` (maintenance).

## Déploiement
- **Impératif** : `docker service create --name web --replicas 5 -p 8080:80 nginx:alpine`, `docker service scale`, `docker service ps`.
- **Déclaratif** : fichier Compose (`docker stack deploy -c docker-compose.yml app`) avec services, réseaux, volumes, secrets, section `deploy` (réplicas, contraintes de placement, limites). `build` est ignoré en Swarm.
- ⚠️ Supprimer une stack supprime tous ses services.

## Rolling update
`--update-parallelism` (tâches simultanées), `--update-delay` (pause entre lots), action en cas d'échec (continue / pause / rollback). Limite l'interruption mais ne la garantit pas : dépend aussi du nombre de réplicas et des ressources.

## Réseau
- **Overlay** : réseau virtuel multi-hôtes en encapsulation **VXLAN** (UDP 4789). Non chiffré par défaut → option IPsec pour la prod.
- **Routing mesh / ingress** : un port publié est ouvert sur **tous** les nœuds ; la requête est routée (IPVS) vers un conteneur sain, même sur un autre nœud.
- **Load balancing interne** : **VIP** (défaut, IP virtuelle + IPVS) ou **DNSRR** (le DNS renvoie toutes les IP des tâches).

## Sécurité – Docker Secrets
Chiffrés au repos (journal Raft), transmis seulement aux nœuds qui en ont besoin (TLS mutuel), montés en **tmpfs** dans `/run/secrets/`, effacés à l'arrêt du conteneur. Mieux que variables d'environnement ou fichiers en clair.

## Résilience (exemple du cours)
Cluster 3 nœuds + service nginx 5 réplicas ; on arrête Docker sur un worker (`systemctl stop docker`) → les tâches de ce nœud passent en `Shutdown/Failed` et le manager en recrée sur les nœuds restants pour retrouver 5 réplicas.

## À retenir
Managers = cerveau + Raft ; workers = exécution ; quorum indispensable ; service = état désiré ; routing mesh ; overlay ; rolling update ; secrets ; stacks = norme en production (Infrastructure as Code).
