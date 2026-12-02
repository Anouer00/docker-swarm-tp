# TP1 – Docker Swarm : installation et validation du cluster

## 1. Objectif
Construire un cluster Docker Swarm de **3 nœuds** (1 manager + 2 workers) sur 3 machines virtuelles Debian 12, puis prouver qu'il fonctionne : Swarm actif, 3 nœuds, 1 manager, workers `Ready/Active`, aucun service déployé.

## 2. Architecture réalisée
| VM | Rôle | IP | Hôte |
|----|------|----|------|
| DOCKER1 | Manager / Leader | 192.168.100.3 | VirtualBox |
| DOCKER2 | Worker | 192.168.100.4 | VirtualBox |
| DOCKER3 | Worker | 192.168.100.5 | VirtualBox |

- Hyperviseur : **VirtualBox 7.2** (VMware demandait un compte Broadcom, j'ai choisi VirtualBox).
- Réseau : **NAT Network `Swarm-NAT`** `192.168.100.0/24`, passerelle `192.168.100.1`. Les VM se voient entre elles et sortent sur Internet (DNS + dépôt Docker).
- OS : Debian 12 (bookworm) amd64, 2 vCPU, 2 Go de RAM, disque 20 Go.
- Docker Engine 29.10.1 + plugin Compose 5.x installés depuis le **dépôt officiel Docker** (pas le paquet `docker.io` de Debian).

## 3. Déroulé et explications

### 3.1 Réseau et noms (`scripts/00-reseau-hostname.sh`, `n.sh`)
Chaque VM reçoit un nom (`DOCKER1..3`) et **une IP statique unique et stable** dans `/etc/network/interfaces`, avec la route par défaut et le DNS. Une IP fixe est indispensable : le manager annonce son adresse aux workers (`--advertise-addr`), elle ne doit donc jamais changer. J'ai ensuite **désactivé le DHCP** du réseau `Swarm-NAT` pour éviter qu'une VM récupère par erreur l'adresse d'une autre (cela m'est arrivé : DOCKER3 avait temporairement reçu `.3`, adresse de DOCKER1, avant redémarrage).

![Carte réseau d'une VM](captures/00-vm-carte-reseau-nat-network.jpg)
![IP, route et ping sur DOCKER1](captures/01-docker1-reseau-ip-route-ping.jpg)
![DHCP désactivé sur Swarm-NAT](captures/02-reseau-swarm-nat-dhcp-desactive.jpg)

### 3.2 Vérification des prérequis (`scripts/01-verif-prerequis.sh`)
Contrôle automatique : Debian 12, architecture amd64, IP dans le bon sous-réseau, route par défaut, ping Internet, résolution DNS de `download.docker.com`, accès HTTPS au dépôt Docker, les 3 nœuds se joignent, pas de pare-feu `ufw` actif.

![Vérifications OK sur DOCKER3](captures/04-verif-prerequis-docker3.jpg)

### 3.3 Snapshots avant installation
Comme demandé, un snapshot **`avant-installation`** est pris sur chaque VM *avant* d'installer Docker : cela permet de revenir en arrière proprement si l'installation échoue.

![Snapshots des 3 VM](captures/03-snapshots-avant-installation.jpg)

### 3.4 Installation de Docker (`scripts/02-installer-docker.sh`)
Étapes : installer `ca-certificates` et `curl`, ajouter la clé GPG officielle (`/etc/apt/keyrings/docker.asc`), déclarer le dépôt `bookworm stable`, installer `docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin`, activer le service, puis tester (`docker version`, `docker info`, `docker run hello-world`, `docker compose version`).

![Docker installé et hello-world sur DOCKER1](captures/05-docker1-install-hello-world.jpg)

### 3.5 Initialisation du Swarm (`scripts/03-swarm-init-manager.sh`)
Sur **DOCKER1 uniquement** :
```bash
docker swarm init --advertise-addr 192.168.100.3
```
Cette commande crée l'autorité de certification du cluster (Root CA), le réseau `ingress`, et fait de DOCKER1 le **Leader** (journal Raft initialisé). `--advertise-addr` précise l'IP annoncée aux autres nœuds.

### 3.6 Jointure des workers (`scripts/04-swarm-join-worker.sh`)
Sur DOCKER1, `docker swarm join-token worker` affiche la commande de jointure ; je l'exécute sur DOCKER2 puis DOCKER3 :
```bash
docker swarm join --token <JETON-SECRET> 192.168.100.3:2377
# This node joined a swarm as a worker.
```
Le **jeton est un secret** : un jeton worker ne donne que le droit d'exécuter des tâches (un jeton manager donnerait aussi le droit de participer au consensus Raft). Il n'est donc écrit nulle part dans ce dépôt, et si un jeton fuite il faut le faire tourner (`docker swarm join-token --rotate worker`).

### 3.7 Validation (`scripts/05-valider-cluster.sh`)
```bash
docker info | grep -A8 Swarm
docker node ls
docker service ls     # attendu : vide
```
Résultat : `Swarm: active`, `Managers: 1`, `Nodes: 3`, DOCKER1 `Leader`, DOCKER2 et DOCKER3 `Ready / Active`, aucun service. Compte rendu complet : [`preuves/validation-cluster.txt`](preuves/validation-cluster.txt).

![Validation du cluster](captures/06-validation-cluster.jpg)

## 4. Ce que j'ai compris (lien avec le cours)
- **Manager vs worker** : le manager garde l'état désiré, planifie les tâches et expose l'API ; les workers exécutent seulement. Ici DOCKER1 est le seul manager, donc **quorum = 1** (formule `N/2 + 1`) et **aucune tolérance de panne** : si DOCKER1 tombe, on ne peut plus modifier le cluster (les tâches déjà lancées continuent sur les workers). En production, on mettrait **3 managers** (quorum 2, 1 panne tolérée).
- **Raft** : algorithme de consensus entre managers ; c'est pourquoi on choisit un nombre **impair** de managers.
- **Ports Swarm** à laisser ouverts entre les nœuds : `2377/tcp` (gestion du cluster), `7946/tcp+udp` (découverte des nœuds), `4789/udp` (trafic VXLAN du réseau overlay). C'est pour cela que le pare-feu `ufw` est vérifié dans le script de prérequis.
- **Service / tâche / conteneur** : le service décrit l'état désiré, la tâche est l'ordre assigné à un nœud, le conteneur est le processus réel. Aucun service n'est déployé dans ce TP, seul le cluster est validé.
- **Disponibilité d'un nœud** : `Active` (reçoit des tâches), `Pause`, `Drain` (vidé pour maintenance). Les 3 nœuds sont `Active`.

## 5. Problèmes rencontrés et solutions
| Problème | Cause | Solution |
|----------|-------|----------|
| VMware inutilisable | Téléchargement conditionné à un compte Broadcom | Utilisation de VirtualBox |
| DOCKER3 avait l'IP de DOCKER1 | DHCP de `Swarm-NAT` encore actif, ancien bail conservé | IP statique, redémarrage, puis DHCP désactivé |
| `Dépôt Docker inaccessible` sur DOCKER2 | `curl` absent de l'installation Debian | `apt-get install curl` (le script d'installation l'installe aussi) |
| Installation de DOCKER2 bloquée à 13 % | VM ralentie (3 VM en parallèle sur l'hôte) | Redémarrage de la VM, l'installateur a repris |
| Avertissements `rcu_preempt … stall` dans la console | Manque de CPU sur l'hôte | Sans conséquence ; surveiller si on déploie des services lourds |

## 6. Retour arrière
`scripts/99-retour-arriere.sh` fait quitter le Swarm (`docker swarm leave`) ; les snapshots `avant-installation` permettent de revenir à l'état sans Docker.

## 7. Contenu du dossier
- `scripts/` : scripts commentés utilisés pour le TP (réseau, prérequis, installation, init, jointure, validation, retour arrière).
- `captures/` : captures d'écran numérotées dans l'ordre du TP (jeton masqué).
- `preuves/` : sortie de validation.
