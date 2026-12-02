# TP1 – Installation et validation d'un cluster Docker Swarm

Anouer OUERGHI – M2 IW

## Ce qu'il fallait faire
Monter un petit cluster Swarm avec 3 machines virtuelles Debian 12 : un manager et deux workers. À la fin, il faut montrer que Swarm est actif, qu'il y a bien 3 nœuds dont 1 manager, que les workers sont `Ready/Active` et qu'aucun service n'est déployé.

## Mon installation
| VM | Rôle | IP |
|----|------|----|
| DOCKER1 | manager (leader) | 192.168.100.3 |
| DOCKER2 | worker | 192.168.100.4 |
| DOCKER3 | worker | 192.168.100.5 |

J'ai utilisé **VirtualBox** : pour VMware il fallait créer un compte Broadcom, j'ai préféré éviter. Les 3 VM sont sur un réseau « NAT Network » que j'ai appelé `Swarm-NAT` (192.168.100.0/24, passerelle 192.168.100.1). Chaque VM a 2 vCPU, 2 Go de RAM et 20 Go de disque. Docker vient du dépôt officiel (version 29.10.1), pas du paquet `docker.io` de Debian.

## Comment j'ai procédé

### 1. Réseau et noms
Chaque VM a un nom (`DOCKER1` à `DOCKER3`) et une adresse IP fixe. C'est important pour Swarm : le manager annonce son IP aux workers avec `--advertise-addr`, donc elle ne doit pas changer. J'ai fait ça avec le script `scripts/00-reseau-hostname.sh` (et `n.sh` qui l'appelle avec les bonnes valeurs).

J'ai ensuite coupé le DHCP du réseau `Swarm-NAT`. J'avais eu un souci : DOCKER3 avait récupéré l'adresse de DOCKER1 pendant un moment, ce qui aurait pu tout casser.

![Carte réseau d'une VM](captures/00-vm-carte-reseau-nat-network.jpg)
![IP, route et ping sur DOCKER1](captures/01-docker1-reseau-ip-route-ping.jpg)
![DHCP désactivé sur Swarm-NAT](captures/02-reseau-swarm-nat-dhcp-desactive.jpg)

### 2. Vérifications avant d'installer
Avant Docker, je vérifie avec `scripts/01-verif-prerequis.sh` que tout est en place : Debian 12, amd64, bonne adresse, route par défaut, accès Internet, DNS, accès au dépôt Docker, les 3 machines se voient et pas de pare-feu `ufw` qui bloquerait Swarm.

![Vérifications sur DOCKER3](captures/04-verif-prerequis-docker3.jpg)

### 3. Snapshots
Comme demandé, j'ai pris un snapshot `avant-installation` de chaque VM avant d'installer quoi que ce soit. Si Docker se passe mal, je peux revenir en arrière.

![Snapshots](captures/03-snapshots-avant-installation.jpg)

### 4. Installation de Docker
Le script `scripts/02-installer-docker.sh` suit la doc officielle : ajout de la clé GPG et du dépôt Docker (bookworm), puis installation de `docker-ce`, `docker-ce-cli`, `containerd.io`, `docker-buildx-plugin` et `docker-compose-plugin`. Je teste avec `docker version`, `docker run hello-world` et `docker compose version`.

![Docker installé, hello-world OK](captures/05-docker1-install-hello-world.jpg)

### 5. Création du Swarm
Sur DOCKER1 seulement :
```bash
docker swarm init --advertise-addr 192.168.100.3
```
DOCKER1 devient manager et leader. En coulisses, Docker crée aussi l'autorité de certification du cluster et le réseau `ingress`.

### 6. Ajout des workers
Sur DOCKER1, `docker swarm join-token worker` affiche la commande à copier. Je la lance sur DOCKER2 puis sur DOCKER3 :
```bash
docker swarm join --token <JETON> 192.168.100.3:2377
# This node joined a swarm as a worker.
```
Le jeton est un secret (celui qui l'a peut ajouter un nœud), donc je ne le mets nulle part dans ce dépôt. S'il fuitait, on le change avec `docker swarm join-token --rotate worker`.

### 7. Validation
```bash
docker info          # section Swarm
docker node ls
docker service ls    # doit être vide
```
Résultat : `Swarm: active`, `Managers: 1`, `Nodes: 3`, DOCKER1 est `Leader`, DOCKER2 et DOCKER3 sont `Ready` / `Active`, aucun service. La sortie complète est dans [`preuves/validation-cluster.txt`](preuves/validation-cluster.txt).

![Validation du cluster](captures/06-validation-cluster.jpg)

## Ce que j'ai retenu
- Avec **un seul manager**, le quorum est de 1 : ça marche, mais si DOCKER1 tombe je ne peux plus rien modifier dans le cluster (les conteneurs déjà lancés continuent de tourner sur les workers). En vrai production, il faudrait 3 managers (quorum de 2, une panne tolérée), toujours en nombre impair à cause de Raft.
- Les workers exécutent seulement ; ils ne participent pas aux décisions.
- Il faut laisser passer 3 ports entre les nœuds : 2377/tcp (gestion du cluster), 7946 tcp/udp (découverte des nœuds) et 4789/udp (réseau overlay). D'où la vérification du pare-feu.
- Un **service** décrit ce qu'on veut, une **tâche** est l'ordre donné à un nœud, et le **conteneur** est ce qui tourne vraiment. Ici je n'en ai pas déployé : le TP s'arrête à la validation du cluster.
- Un nœud peut être `Active`, en `Pause` ou en `Drain` (on le vide pour faire de la maintenance).

## Les problèmes que j'ai eus
- **VMware** : impossible sans compte Broadcom, donc VirtualBox.
- **DOCKER3 avec l'IP de DOCKER1** : le DHCP du réseau était encore actif. J'ai mis des IP fixes, redémarré la VM, puis désactivé le DHCP.
- **« Dépôt Docker inaccessible » sur DOCKER2** : `curl` n'était pas installé sur la VM. Un `apt-get install curl` a réglé ça.
- **DOCKER2 bloquée à 13 % pendant l'installation de Debian** : la machine hôte était un peu juste avec 3 VM en même temps. J'ai redémarré la VM et l'installation a repris.
- **Messages `rcu_preempt … stall` dans la console** : même cause (manque de CPU sur l'hôte). Rien de grave ici, mais à surveiller si je déploie des services plus lourds.

## Revenir en arrière
`scripts/99-retour-arriere.sh` fait quitter le Swarm à un nœud. Sinon je peux restaurer le snapshot `avant-installation`.

## Contenu du dossier
- `scripts/` : les scripts utilisés
- `captures/` : les captures dans l'ordre du TP
- `preuves/` : la sortie de la validation
