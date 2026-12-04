# Docker Swarm : compte rendu des TP 1 à 6

**Anouer OUERGHI – M2 IW**
Cours : *Clusteurisation de conteneurs* (Docker Swarm), Yanis AFENDOU

Ce document est mon compte rendu unique pour les six TP. Je l'ai écrit comme un seul récit : on part de trois machines vides et on arrive à un cluster de cinq nœuds qui héberge une application multi-tiers, qu'on met à jour sans coupure et dont le mot de passe de base de données est protégé par un secret. Chaque TP a malgré tout son dossier avec le compte rendu détaillé, les scripts et toutes les captures ; je renvoie vers ces dossiers quand c'est utile.

Tout a été réalisé sur mes machines virtuelles VirtualBox, et seulement ce que j'ai réellement observé est affirmé ici. Quand j'ai dû m'écarter d'un sujet, je le dis (section 12).

## Sommaire

1. [Les TP en un coup d'œil](#1-les-tp-en-un-coup-dœil)
2. [Mon environnement et ma méthode](#2-mon-environnement-et-ma-méthode)
3. [Le fil conducteur : l'histoire de mon cluster](#3-le-fil-conducteur--lhistoire-de-mon-cluster)
4. [TP1 – Monter le cluster](#4-tp1--monter-le-cluster)
5. [TP2 – Déployer un service et tester la résilience](#5-tp2--déployer-un-service-et-tester-la-résilience)
6. [TP3 – Une application multi-tiers avec Docker Stack](#6-tp3--une-application-multi-tiers-avec-docker-stack)
7. [TP4 – Trois managers, quorum et panne d'un manager](#7-tp4--trois-managers-quorum-et-panne-dun-manager)
8. [TP5 – Rolling update et rollback](#8-tp5--rolling-update-et-rollback)
9. [TP6 – Gestion des secrets](#9-tp6--gestion-des-secrets)
10. [Ce que l'ensemble des TP m'a appris](#10-ce-que-lensemble-des-tp-ma-appris)
11. [Les problèmes que j'ai rencontrés](#11-les-problèmes-que-jai-rencontrés)
12. [Écarts avec les sujets](#12-écarts-avec-les-sujets)
13. [Limites du cluster tel que je l'ai monté](#13-limites-du-cluster-tel-que-je-las-monté)
14. [Contenu du dépôt et sécurité](#14-contenu-du-dépôt-et-sécurité)

---

## 1. Les TP en un coup d'œil

| TP | Ce qu'il fallait faire | Ce que j'ai obtenu | Dossier détaillé |
|---|---|---|---|
| TP1 | Installer un cluster Swarm sur 3 VM Debian 12 | Swarm actif, 3 nœuds (1 manager leader, 2 workers `Ready/Active`), aucun service | [TP1](TP1-docker-swarm/README.md) |
| TP2 | Déployer nginx, changer les réplicas, éteindre un nœud | Service replicated, scale 2 → 3 → 1, tâche replanifiée automatiquement après l'arrêt de DOCKER2 | [TP2](TP2-docker-swarm-resilience/README.md) |
| TP3 | Déployer la Voting App (5 services) avec `docker stack deploy` | Application complète fonctionnelle, 2 réseaux overlay, volume PostgreSQL, scale de `vote` | [TP3](TP3-docker-stack-vote/README.md) |
| TP4 | Passer à 3 managers, comprendre le quorum Raft, simuler une panne | 5 nœuds dont 3 managers, panne de DOCKER4 sans perte de service, retour à la normale | [TP4](TP4-docker-swarm-managers/README.md) |
| TP5 | Personnaliser l'image, la distribuer, rolling update, rollback | Mise à jour de `tp3_vote` vers `votingapp_vote:2.0` sans interruption, puis rollback manuel | [TP5](TP5-docker-swarm-rolling-update/README.md) |
| TP6 | Remplacer le mot de passe en clair par un secret Swarm | `tp3_db` lit son mot de passe dans `/run/secrets/`, données conservées | [TP6](TP6-docker-swarm-secrets/README.md) |

Les notes de révision du cours sont dans [`notes-cours/`](notes-cours/swarm-fiche-revision.md).

## 2. Mon environnement et ma méthode

**Matériel et logiciels.** Un seul PC Windows qui héberge toutes les VM avec **VirtualBox**. J'ai choisi VirtualBox plutôt que VMware parce que VMware demandait la création d'un compte Broadcom. Chaque VM : Debian 12, 2 vCPU, 2 Go de RAM, 20 Go de disque. Docker Engine 29.10.1 installé depuis le dépôt officiel de Docker (le sujet cite la 29.9.2 ; c'est la version la plus récente que j'avais, et elle est identique sur tous mes nœuds).

**Réseau.** Les VM sont sur un « NAT Network » VirtualBox que j'ai nommé `Swarm-NAT` : 192.168.100.0/24, passerelle 192.168.100.1, DHCP désactivé et adresses fixes. Pour voir les pages web depuis Windows, j'ai ajouté des redirections de ports : `127.0.0.1:8080` et `127.0.0.1:8081` vers 192.168.100.3.

**Mon cluster final :**

| VM | IP | Rôle en fin de TP4 |
|---|---|---|
| DOCKER1 | 192.168.100.3 | manager, **leader** |
| DOCKER2 | 192.168.100.4 | worker |
| DOCKER3 | 192.168.100.5 | worker |
| DOCKER4 | 192.168.100.6 | manager (`Reachable`) |
| DOCKER5 | 192.168.100.7 | manager (`Reachable`) |

**Comment je travaille.** Dans la console des VM, je n'ai pas de copier-coller depuis Windows. Pour ne pas retaper des commandes longues (avec le risque de faute que ça comporte), j'ai regroupé les commandes de chaque TP dans des **scripts**, placés dans un petit disque ISO que je monte dans la VM. Chaque script affiche la commande (`$ commande`) avant son résultat, donc les captures montrent à la fois ce que j'ai lancé et ce qui s'est passé. Les scripts sont dans le dossier `scripts/` de chaque TP.

**Règle que je me suis fixée : aucun secret dans ce dépôt.** Ni jeton de jointure Swarm, ni clé SSH privée, ni mot de passe réel. Le seul mot de passe qui apparaît est `postgres`, celui du laboratoire (il est dans le `compose.yml` du sujet) ; je précise à chaque fois où il est visible.

## 3. Le fil conducteur : l'histoire de mon cluster

Les TP ne sont pas six exercices indépendants : chacun repart du résultat du précédent.

1. **TP1** : je transforme trois VM Docker isolées en cluster. C'est la base : un manager, deux workers.
2. **TP2** : je déploie un premier service et je regarde ce que Swarm en fait : où il place les tâches, comment il réagit si j'en retire, et surtout ce qu'il fait quand un nœud disparaît.
3. **TP3** : au lieu d'un service isolé, je déploie une vraie application avec un fichier déclaratif (stack). C'est cette application, la Voting App, qui sert de fil rouge pour la suite.
4. **TP4** : jusqu'ici tout reposait sur un seul manager, un point faible que j'avais déjà noté au TP1 et au TP2. J'ajoute deux managers pour obtenir un vrai quorum Raft, et je mesure ce que cela change quand l'un d'eux tombe.
5. **TP5** : l'application évolue. Je modifie l'image du service `vote`, je la fais passer en version 2.0 par rolling update, puis je reviens en arrière.
6. **TP6** : dernière faiblesse, le mot de passe de PostgreSQL écrit en clair depuis le TP3. Je le déplace dans un secret Swarm, sans perdre les votes.

Le schéma d'ensemble tient en une phrase : **Swarm compare en permanence l'état désiré (ce que j'ai déclaré) à l'état réel (ce qui tourne) et corrige l'écart.** Presque tout ce que j'ai observé dans les six TP en est une illustration : replanification après une panne, scale, rolling update, rollback.

---

## 4. TP1 – Monter le cluster

**Objectif.** Un cluster Swarm de 3 VM Debian 12 (1 manager, 2 workers), validé par `docker info`, `docker node ls` et `docker service ls`.

**Ce que j'ai fait.**
- Noms d'hôte et adresses IP fixes pour DOCKER1 (.3), DOCKER2 (.4), DOCKER3 (.5). C'est indispensable : le manager annonce son adresse (`--advertise-addr`) aux workers, elle ne doit donc pas changer.
- Vérifications avant installation (système, route, DNS, accès au dépôt Docker, ping entre VM, pas de pare-feu `ufw` qui bloquerait Swarm).
- Un snapshot `avant-installation` de chaque VM, pour pouvoir revenir en arrière.
- Installation de Docker selon la documentation officielle, test avec `hello-world`.
- `docker swarm init --advertise-addr 192.168.100.3` sur DOCKER1, puis `docker swarm join --token <JETON> 192.168.100.3:2377` sur DOCKER2 et DOCKER3.

**Résultat observé.** `Swarm: active`, `Managers: 1`, `Nodes: 3`. DOCKER1 est `Leader`, DOCKER2 et DOCKER3 sont `Ready/Active`, et `docker service ls` est vide.

![Validation du cluster](TP1-docker-swarm/captures/06-validation-cluster.jpg)

**Ce que j'en retiens.**
- Un seul manager signifie un quorum de 1 : ça fonctionne, mais si DOCKER1 tombe, plus aucune modification possible (les conteneurs déjà lancés continuent). C'est ce qui motive le TP4.
- Il faut laisser passer 3 ports entre les nœuds : **2377/tcp** (gestion du cluster), **7946 tcp/udp** (découverte des nœuds), **4789/udp** (réseau overlay).
- Le jeton de jointure est un secret : celui qui le connaît peut ajouter un nœud. Il n'est nulle part dans ce dépôt. On le renouvelle avec `docker swarm join-token --rotate worker`.
- `docker swarm init` a aussi créé en coulisses l'autorité de certification du cluster et le réseau `ingress`.

**Difficultés.** Pas de VMware sans compte Broadcom, donc VirtualBox. DOCKER3 avait récupéré l'IP de DOCKER1 via le DHCP du réseau : j'ai fixé les IP puis coupé le DHCP. Un dépôt Docker « inaccessible » sur DOCKER2 venait simplement de l'absence de `curl`. Une installation de Debian bloquée à 13 % et des messages `rcu_preempt stall` : l'hôte était juste en ressources avec trois VM en parallèle.

→ Détail, scripts et 7 captures : [TP1](TP1-docker-swarm/README.md).

---

## 5. TP2 – Déployer un service et tester la résilience

**Objectif.** Déployer nginx en service replicated, regarder le placement des tâches, changer le nombre de réplicas, éteindre un nœud qui héberge une tâche, vérifier le retour à la normale, nettoyer.

**Ce que j'ai fait.**
- `docker service create --name web-test --replicas 2 --publish published=8080,target=80 nginx:alpine` : 2/2, une tâche sur DOCKER1, l'autre sur DOCKER3.
- Inspection du service (mode `Replicated`, port publié en mode `ingress`) et `curl -I` sur le port 8080 : `200 OK`.
- `docker service scale web-test=3` (une tâche par nœud) puis `web-test=1`.
- Arrêt de DOCKER2 depuis VirtualBox (arrêt ACPI), observation depuis DOCKER1, redémarrage, vérification, nettoyage.

**Résultat observé.**
- Après l'arrêt de DOCKER2, `docker node ls` la montre `Down`. Une **nouvelle tâche** apparaît sur DOCKER3 et l'ancienne passe en `Shutdown` : Swarm a recréé la tâche pour revenir à l'état désiré d'un réplica.
- Juste après la panne, `docker service ls` a affiché `2/1` un court instant : l'ancienne tâche est encore comptée `Running` tant que DOCKER2 ne répond pas.
- Quand DOCKER2 revient (`Ready/Active`), **la tâche ne retourne pas dessus** : Swarm ne rééquilibre pas ce qui tourne bien.

![DOCKER2 Down, tâche replanifiée](TP2-docker-swarm-resilience/captures/07-docker2-down-tache-replanifiee.jpg)

**Un écart que j'ai géré.** Après `scale web-test=1`, Swarm avait gardé la dernière tâche sur le **manager** DOCKER1. Or éteindre le manager de mon cluster à un seul manager m'aurait fait perdre le quorum. J'ai donc mis DOCKER1 en `drain` (`docker node update --availability drain DOCKER1`) : la tâche est partie sur DOCKER2, que j'ai pu éteindre sans risque. Puis j'ai remis DOCKER1 en `active`.

![Drain de DOCKER1](TP2-docker-swarm-resilience/captures/05-drain-docker1-tache-sur-docker2.jpg)

**Questions du sujet et mes réponses.**

| Question | Réponse |
|---|---|
| Manager et worker ? | Le manager garde l'état, décide du placement et reçoit les commandes ; les managers se synchronisent avec Raft. Les workers exécutent seulement. |
| Service replicated et réplicas ? | On déclare un nombre de copies (tâches) voulu, Swarm les répartit et corrige tout écart. Le mode `global` met une tâche par nœud. |
| Pourquoi 8080 répond via le manager alors que la tâche est ailleurs ? | Routing mesh (réseau `ingress`) : le port publié est ouvert sur tous les nœuds, qui transmettent la requête à une tâche saine. |
| Que fait le manager si un nœud tombe ? | Il détecte le nœud `Down`, considère ses tâches perdues et en crée de nouvelles ailleurs. |
| Arrêt d'une VM ou réduction des réplicas ? | Avec `scale`, je change l'état désiré, Swarm ne recrée rien. Avec la panne, l'état désiré est inchangé donc Swarm replanifie. |
| Pourquoi garder le jeton secret ? | Avec le jeton et l'accès au port 2377, on peut ajouter un nœud (manager si c'est le jeton manager). On le change avec `--rotate`. |
| Comment confirmer le retour de DOCKER2 ? | `docker node ls` (`Ready/Active`), `docker service ps`, `docker service ls` à 1/1, et `docker info` sur DOCKER2 (`Swarm: active`). |
| `docker service ls` après nettoyage ? | Seulement l'en-tête, aucun service. |

→ Détail et 9 captures : [TP2](TP2-docker-swarm-resilience/README.md).

---

## 6. TP3 – Une application multi-tiers avec Docker Stack

**Objectif.** Déployer la Voting App de Docker (« Cats vs Dogs ») avec `docker stack deploy` : `vote` (interface), `redis` (file d'attente), `worker` (écrit les votes en base), `db` (PostgreSQL) et `result` (page de résultats). Vérifier services, réseaux, volume, tester les pages, mettre `vote` à l'échelle, nettoyer sans supprimer le volume.

**Ce que j'ai fait.**
- Un label sur DOCKER1 (`tp3.db=true`) qui sert de contrainte de placement : PostgreSQL ne peut tourner que là, puisque son volume est local.
- `docker compose config --quiet` pour valider le fichier (avec l'avertissement normal que `deploy.placement` n'est lu que par Swarm), puis `docker stack deploy --compose-file compose.yml tp3`.
- Vérification des réseaux et du volume, test des deux pages web, `docker service scale tp3_vote=3` puis `=2`, `docker stack rm tp3`.

**Résultat observé.** Cinq services `Running` : `tp3_db` sur DOCKER1 (imposé), `tp3_redis` sur DOCKER2, `tp3_result` sur DOCKER3, `tp3_vote` 2/2, `tp3_worker` sur DOCKER1. Deux réseaux **overlay** (`tp3_frontend`, `tp3_backend`) et un volume local `tp3_db-data` sur DOCKER1.

![Services et tâches de la stack](TP3-docker-stack-vote/captures/03-deploiement-stack-services-taches.jpg)

J'ai testé toute la chaîne : voté « Cats » dans un navigateur, « Dogs » dans un autre (l'application ne compte qu'un vote par navigateur), et la page de résultats a affiché 2 votes, 50 % / 50 %. Donc vote → Redis → worker → PostgreSQL → result fonctionne.

![Page de résultats](TP3-docker-stack-vote/captures/09-page-resultats.jpg)

`docker stack rm tp3` supprime services et réseaux, mais **pas** le volume : `tp3_db-data` est toujours là, avec les votes.

**Questions du sujet et mes réponses.**

| Question | Réponse |
|---|---|
| `docker compose up` et `docker stack deploy` ? | Le premier lance des conteneurs sur une seule machine ; le second envoie la description à un cluster Swarm, qui crée des services répartis, avec réseaux overlay, réplicas et placement. `deploy:` est lu par Swarm, `build:` est ignoré. |
| Pourquoi cinq services séparés ? | Un rôle par service : on peut les mettre à l'échelle, mettre à jour ou redémarrer indépendamment. |
| Pourquoi Redis et PostgreSQL ne sont pas exposés ? | Seuls `vote`, `worker` et `result` leur parlent, à l'intérieur des réseaux. Pas de port publié, donc moins de surface d'attaque. |
| À quoi servent `frontend` et `backend` ? | Réseaux virtuels sur tous les nœuds (VXLAN) avec DNS interne, et isolation : `vote` n'atteint pas la base, seul `worker` fait le pont. |
| Pourquoi le volume n'est pas répliqué ? | Un volume `local` vit sur le disque du nœud ; Swarm ne copie pas les données. Il faudrait NFS, Ceph ou une réplication au niveau PostgreSQL. |
| Si DOCKER1 tombe ? | La contrainte empêche de replanifier `db` ailleurs : elle reste en attente, la base est indisponible. |
| Supprimer la stack ou le volume ? | `stack rm` garde les volumes ; `volume rm` efface définitivement les données. |
| Pourquoi `vote` à 3 ne rend pas l'appli HA ? | Les autres services n'ont qu'un réplica, la base est liée à DOCKER1 avec un stockage local. |
| Pourquoi scaler une interface web ? | Elle est sans état : n'importe quelle réplique répond à n'importe quelle requête. |
| Souhaitées ou `Running` ? | Les souhaitées sont l'état déclaré, les `Running` l'état réel ; Swarm travaille à les faire coïncider. |
| Rôle de `ingress` ? | Le port publié est ouvert sur tous les nœuds et la requête est routée vers une tâche saine. |

→ Détail, `compose.yml` et 13 captures : [TP3](TP3-docker-stack-vote/README.md).

---

## 7. TP4 – Trois managers, quorum et panne d'un manager

**Objectif.** Passer de 1 manager + 2 workers à **3 managers + 2 workers**, créer DOCKER4 et DOCKER5 à partir de DOCKER1, les joindre au cluster comme managers, puis comprendre le quorum en arrêtant Docker sur DOCKER4 (jamais sur DOCKER1).

**Ce que j'ai fait.**
- Deux clones **intégraux** de DOCKER1, faits à partir du snapshot propre `avant-installation` (pas de l'état actuel, sinon j'aurais copié l'identité Swarm de DOCKER1). Pour éviter un conflit d'IP, j'ai débranché le câble réseau des clones avant leur premier démarrage, puis personnalisé nom, IP, `machine-id` et clés SSH.
- Installation de Docker sur les deux clones, vérification de la connectivité (ping, ports 2377 et 7946), Swarm inactif avant la jonction.
- Jonction comme managers, avec le jeton transmis par un script **sans jamais l'afficher** ni l'écrire dans un fichier.
- Pour observer quelque chose, une petite stack de test : nginx (4 réplicas, sans contrainte) et redis (1 réplica, contraint à DOCKER1).
- `systemctl stop docker` sur DOCKER4 seulement, observation, puis `systemctl start docker`.

**Le quorum, ce que j'ai retenu.** Quorum = ⌊N / 2⌋ + 1.

| Managers configurés | Quorum | Pannes tolérées |
|---|---|---|
| 1 | 1 | 0 |
| 3 | 2 | 1 |
| 5 | 3 | 2 |
| 7 | 4 | 3 |

On prend un nombre **impair** : 4 managers ne tolèrent qu'une panne, comme 3. Je n'ai testé que le cas à 1 panne (le sujet interdit d'arrêter deux managers) ; la perte de quorum reste de la théorie pour moi.

**Résultat observé.**
- Fin d'étape : 5 nœuds `Ready/Active`, 3 managers, DOCKER1 `Leader`, DOCKER4 et DOCKER5 `Reachable`.

![5 nœuds, 3 managers](TP4-docker-swarm-managers/captures/11-docker1-node-ls-5-noeuds.jpg)

- Pendant la panne de DOCKER4 : il apparaît `Down` / `Unreachable`, mais mes commandes sur DOCKER1 répondent normalement, preuve que le quorum (2 managers sur 3) est maintenu. La tâche `tp4_web` qui était sur DOCKER4 est recréée sur DOCKER2, le service reste à 4 réplicas. `tp4_cache`, lié à DOCKER1, n'est pas touché.

![Pendant la panne de DOCKER4](TP4-docker-swarm-managers/captures/15-pendant-incident-docker4-down.jpg)

- Au retour de DOCKER4, tout est de nouveau `Ready/Active` et **Swarm ne rééquilibre pas** : la tâche reste sur DOCKER2.

**Ce qui s'est mal passé, et que j'ai documenté.** Ma première jonction de DOCKER4 a échoué avec `certificate has expired or is not yet valid` : les clones, repartis de l'état enregistré du snapshot, avaient une horloge en retard de plusieurs heures. Swarm utilise des certificats, une horloge fausse suffit à bloquer. J'ai recalé l'heure, puis la jonction a marché. Cette tentative avait laissé un **nœud fantôme** (`Unknown`) dans `docker node ls` ; je l'ai supprimé avec `docker node rm --force` avant de refaire la jonction, sinon j'aurais eu 6 nœuds.

![Le nœud fantôme](TP4-docker-swarm-managers/captures/09-noeud-fantome-apres-join-rate.jpg)

**Ce que j'en retiens.**
- Un manager qui tombe n'arrête pas les applications : les services sans contrainte sont replanifiés en quelques secondes. Les services liés à un nœud (contrainte, volume local) n'ont pas cette souplesse.
- Cloner une VM demande des précautions : nouvelle adresse MAC, nouveau `machine-id`, nouveau nom, nouvelle IP, jamais cloner une VM déjà dans un Swarm, et surveiller l'horloge.
- Après un `join` raté, toujours refaire `docker node ls`.

→ Détail et 20 captures : [TP4](TP4-docker-swarm-managers/README.md).

---

## 8. TP5 – Rolling update et rollback

**Objectif.** Personnaliser la Voting App (un bandeau « VERSION 2.0 »), construire l'image `votingapp_vote:2.0`, la distribuer à la main sur les nœuds, mettre à jour `tp3_vote` par rolling update (un réplica à la fois, 10 s de délai, 30 s de surveillance, rollback automatique en cas d'échec), valider la V2, puis revenir en arrière.

**Remise en place.** Le sujet suppose la stack `tp3` en marche avec 3 réplicas de `tp3_vote`, alors que je l'avais supprimée à la fin du TP3. Je l'ai redéployée, puis `docker service scale tp3_vote=3`. J'ai aussi installé SSH sur les nœuds (le sujet utilise `ssh` et `scp` depuis DOCKER1), en **connexion par clé uniquement** : `PermitRootLogin prohibit-password`, `PasswordAuthentication no`.

**Ce que j'ai fait.**
- Clone du dépôt `example-voting-app`, bandeau inséré dans `templates/index.html` (seul le visuel change), lecture du Dockerfile (trois stages : `base`, `dev`, `final`).
- `docker build --target final -t votingapp_vote:2.0` : 243 Mo sur disque.
- Une image construite sur DOCKER1 n'existe que sur DOCKER1 : `docker save` en archive `.tar` (57 Mo), `scp` vers les quatre autres nœuds, `docker load` sur chacun.
- Le rolling update :

```bash
docker service update --image votingapp_vote:2.0 \
  --update-parallelism 1 --update-delay 10s --update-monitor 30s \
  --update-failure-action rollback --update-order stop-first tp3_vote
```

**Résultat observé.**
- Le service converge (`Service tp3_vote converged`) après environ une minute et demie : trois remplacements, avec le délai de 10 s et la surveillance de 30 s.
- La page affiche le bandeau bleu « VERSION 2.0 » ; le vote fonctionne toujours, et l'identifiant de conteneur en bas de page change d'un rechargement à l'autre, preuve que plusieurs tâches V2 répondent.

![V2 avec bandeau](TP5-docker-swarm-rolling-update/captures/13-navigateur-v2-bandeau.jpg)

- `docker service rollback tp3_vote` : retour à l'image d'origine, trois tâches `Running`, `grep -c "VERSION 2.0"` renvoie **0**. L'historique de `docker service ps` montre les trois générations de tâches.

![Rollback](TP5-docker-swarm-rolling-update/captures/15-rollback-image-ps-curl.jpg)

Le vote que j'ai fait pendant la validation est resté dans la base : ni le rolling update ni le rollback ne touchent au volume.

**Questions du sujet et mes réponses (résumé).**

| Question | Réponse |
|---|---|
| Rôle du Dockerfile ? | La recette de construction d'une image : base, dépendances, fichiers, port, commande de démarrage. |
| Image et conteneur ? | L'image est un modèle en lecture seule ; le conteneur en est une instance en cours d'exécution. |
| Pourquoi l'image n'est pas disponible partout ? | Elle est dans le stockage local du démon qui l'a construite ; Swarm ne copie pas les images, et la mienne n'est dans aucun registre. |
| `docker save` / `docker load` ? | Exporter une image en archive et la recharger : transporter sans registre. |
| Pourquoi distribuer avant ? | Sinon une tâche placée sur un nœud sans l'image échoue (`No such image`) et déclenche le rollback. |
| `--update-parallelism` ? | Nombre de tâches mises à jour en même temps. |
| `start-first` et `stop-first` ? | `start-first` démarre la nouvelle avant d'arrêter l'ancienne (pas de coupure, plus de ressources) ; `stop-first` fait l'inverse. |
| `--update-monitor` ? | Durée de surveillance d'une tâche après sa mise à jour avant de la juger réussie. |
| `pause` ou `rollback` ? | `pause` s'arrête et attend un humain ; `rollback` restaure seul la config précédente. |
| `service update` ou `stack deploy` ? | Le premier modifie un service dans le cluster ; le second applique un fichier Compose entier. |
| Pourquoi le Compose n'est pas modifié ? | Swarm garde l'état dans son Raft ; `service update` agit dessus, pas sur un fichier du disque. Il faut donc tenir le fichier à jour soi-même. |
| Pourquoi vérifier après un rollback ? | Pour confirmer que les 3 réplicas tournent, avec la bonne image, et tester l'application. |
| Quand préférer un registre ? | Dès que le cluster grandit ou évolue, pour les versions partagées, l'intégration continue et la sécurité. |

→ Détail et 17 captures : [TP5](TP5-docker-swarm-rolling-update/README.md).

---

## 9. TP6 – Gestion des secrets

**Objectif.** Le mot de passe de PostgreSQL est écrit en clair dans le `compose.yml` depuis le TP3. Auditer, créer un secret Swarm `tp6_db_password`, le tester avec un service jetable, migrer `tp3_db` vers `POSTGRES_PASSWORD_FILE=/run/secrets/tp6_db_password` **sans perdre les données** (donc sans supprimer le volume ni la stack), vérifier, répondre aux questions.

**Ce que j'ai fait.**
1. **Audit.** `docker service inspect tp3_db` affiche `POSTGRES_PASSWORD=postgres` en clair : n'importe qui avec accès à l'API Docker le lit, sans même ouvrir le fichier Compose. État de départ relevé : 3 votes en base (2 pour `a`, 1 pour `b`).
2. **Création du secret** depuis un fichier temporaire en droits 600, supprimé ensuite avec `shred -u`.
3. **Service de test** `tp6_secret_test` (alpine) avec `--secret tp6_db_password` : dans le conteneur, le secret est un fichier `/run/secrets/tp6_db_password` (root, 0444, 8 octets). Dans la spécification du service, il n'apparaît que comme une **référence**.
4. **Migration** du `compose.yml` : trois changements (voir le diff ci-dessous), avec copie de sauvegarde avant.
5. **Redéploiement** par `docker stack deploy`, puis vérifications.

```diff
       POSTGRES_USER: "postgres"
-      POSTGRES_PASSWORD: "postgres"
+      POSTGRES_PASSWORD_FILE: /run/secrets/tp6_db_password
+    secrets:
+      - tp6_db_password
     volumes:
...
+secrets:
+  tp6_db_password:
+    external: true
```

**Le piège du sujet.** L'image PostgreSQL ne lit `POSTGRES_PASSWORD` / `POSTGRES_PASSWORD_FILE` que pour initialiser un répertoire de données **vide**. Mon volume est déjà initialisé : changer la variable ne change pas le mot de passe enregistré dans la base. J'ai donc mis dans le secret **la même valeur** : la migration change *où* le conteneur trouve le mot de passe, pas le mot de passe.

**Résultat observé.**
- `docker service inspect tp3_db` ne montre plus que `POSTGRES_PASSWORD_FILE=/run/secrets/tp6_db_password` : plus de mot de passe dans l'environnement du service.
- Les données sont intactes : `select vote, count(*) from votes group by vote` renvoie toujours `a = 2`, `b = 1`.
- Pages de vote et de résultats en HTTP 200 ; un vote de test passe de bout en bout (vote → Redis → worker → PostgreSQL) : `b` passe à 2, soit 4 votes, 50 % / 50 %.

![Après migration : secret monté, plus de mot de passe dans l'environnement, données intactes](TP6-docker-swarm-secrets/captures/11-apres-migration-secret-monte-env-sans-mdp-donnees-intactes.jpg)

![Résultats après migration](TP6-docker-swarm-secrets/captures/13-navigateur-resultats-apres-migration.jpg)

**Ce qui m'a surpris.**
- `docker stack deploy` réapplique **tout** le fichier : `tp3_vote` est repassé de 3 à 2 réplicas, parce que mon `service scale` du TP5 n'avait jamais été écrit dans le Compose. C'est la dérive entre le déclaratif et le cluster.
- Le worker a planté quand la base a redémarré, puis Swarm l'a relancé tout seul : il faut s'attendre à quelques secondes de coupure à chaque redémarrage de la base.

**Questions du sujet et mes réponses (résumé).**

| Question | Réponse |
|---|---|
| Où sont stockées les variables d'environnement ? | Dans la spécification du service (dans le Raft des managers), dans l'environnement du conteneur et dans le fichier Compose. |
| Qui peut les consulter ? | Toute personne qui a accès à l'API Docker d'un manager (root ou groupe `docker`). |
| Variable ou secret ? | La variable est stockée et affichée en clair ; le secret est géré à part, absent de la spec (juste une référence), chiffré dans le Raft et fourni sous forme de fichier. |
| Rôle des Docker Secrets ? | Stocker et distribuer des données sensibles aux seuls services qui en ont besoin. |
| Pourquoi pas de mot de passe dans le Compose ? | Le fichier est copié, partagé, versionné ; la valeur y reste indéfiniment et se retrouve dans la config du service. |
| Où sont montés les secrets ? | Dans `/run/secrets/<nom>`, fichiers en mémoire (tmpfs). |
| Accessible à tous les services ? | Non, seulement à ceux qui le déclarent, et aux nœuds qui hébergent leurs tâches. |
| `secret ls` et `secret inspect` ? | Métadonnées seulement (ID, nom, dates, étiquettes), jamais la valeur. |
| Pourquoi chiffrer ? | Les secrets circulent entre nœuds (TLS mutuel) et sont stockés dans le Raft (chiffrement au repos). |
| Rôle de `external: true` ? | Le secret existe déjà dans Swarm ; la stack le référence sans le créer ni le supprimer. |
| `POSTGRES_PASSWORD` et `_FILE` ? | La première contient le mot de passe, la seconde le chemin d'un fichier dont l'image lit le contenu. |
| Pourquoi le mot de passe existant ne change pas ? | Ces variables ne servent qu'à initialiser un répertoire vide ; le rôle est déjà enregistré dans la base. |
| Pourquoi conserver le volume ? | Il contient la base et le mot de passe du rôle ; le supprimer perdrait les votes. |
| Risques des variables d'environnement ? | Visibles dans `service inspect` et `docker inspect`, dans `/proc/<pid>/environ`, héritées par les processus enfants, copiées avec le Compose, parfois dans des journaux. |
| Précautions en entreprise ? | Mots de passe uniques et renouvelés, un secret par besoin, rien dans Git, accès à l'API Docker limité, `docker swarm update --autolock=true`, sauvegardes chiffrées, coffre-fort (type Vault), rotation (un secret Swarm est immuable : on en crée un nouveau). |

**Honnêteté sur les limites d'un secret.** J'ai pu lire le secret avec un simple `docker exec` : il n'est **pas** une protection contre root sur le nœud qui héberge le conteneur. Et je n'ai pas exécuté le retour arrière (je l'ai seulement décrit : remettre le Compose d'avant et redéployer ; le volume n'est jamais touché).

→ Détail, Compose avant/après et 14 captures : [TP6](TP6-docker-swarm-secrets/README.md).

---

## 10. Ce que l'ensemble des TP m'a appris

| Notion du cours | Où je l'ai vue concrètement |
|---|---|
| Managers, workers, Raft | TP1 (1 manager), TP4 (3 managers, panne de DOCKER4) |
| Quorum ⌊N/2⌋+1 | TP4 : 2 managers sur 3 suffisent, commandes toujours possibles |
| Service, tâche, conteneur | TP2 : une tâche remplacée par une nouvelle, jamais « réparée » |
| État désiré et réconciliation | TP2 (panne), TP3 (scale), TP4 (panne d'un manager), TP5 (`stack deploy` contre `service scale`), TP6 (`vote` repassé à 2) |
| Replicated et global | TP2 (replicated) ; global vu en théorie seulement |
| `drain`, `pause`, `active` | TP2 : `drain` de DOCKER1 pour déplacer une tâche |
| Stack déclarative | TP3, TP6 : un fichier décrit services, réseaux, volumes, secrets |
| Réseaux overlay (VXLAN) | TP3 : `tp3_frontend` et `tp3_backend`, isolation entre `vote` et la base |
| Routing mesh et `ingress` | TP2, TP3, TP5 : le port publié répond sur n'importe quel nœud |
| Rolling update, rollback | TP5 : parallélisme, délai, surveillance, `rollback` |
| Secrets | TP6 : `/run/secrets/`, chiffrement, `external: true`, `POSTGRES_PASSWORD_FILE` |
| Sécurité du cluster | Jetons de jointure (TP1, TP4), SSH par clé (TP5), secrets (TP6) |

Quelques idées que je retiens plus que les autres :

- **Swarm vise un état, pas une action.** Je ne dis pas « lance ceci », je déclare ce que je veux, et Swarm le maintient. Cela explique la replanification, mais aussi que `stack deploy` écrase mes `service scale` manuels.
- **Haute disponibilité ne veut pas dire « plusieurs réplicas ».** Au TP3, `vote` à 3 réplicas ne protège de rien si la base reste unique, liée à un nœud et à un volume local.
- **Le déclaratif et le cluster peuvent diverger.** `service update`, `service scale` et `rollback` modifient le cluster, pas mes fichiers. Il faut garder les fichiers à jour.
- **Un secret change l'endroit, pas la confiance.** Le mot de passe n'est plus dans la configuration, mais il reste lisible par root sur le nœud.

## 11. Les problèmes que j'ai rencontrés

| TP | Problème | Cause | Solution |
|---|---|---|---|
| TP1 | Pas de VMware | Compte Broadcom exigé | VirtualBox |
| TP1 | DOCKER3 avec l'IP de DOCKER1 | DHCP encore actif | IP fixes, DHCP coupé |
| TP1 | Dépôt Docker « inaccessible » | `curl` absent | `apt-get install curl` |
| TP1 | Installation figée, `rcu_preempt stall` | Hôte juste en ressources | Redémarrer la VM |
| TP2 | Dernière tâche sur le manager | Placement décidé par Swarm | `drain` de DOCKER1 |
| TP2 | ISO verrouillé dans la VM | VM qui le retenait | Éjection forcée dans VirtualBox |
| TP4 | Jonction : `certificate ... not yet valid` | Horloge des clones en retard | Recaler l'heure |
| TP4 | Nœud fantôme `Unknown` | Jonction ratée | `docker node rm --force` |
| TP4 | Script d'installation arrêté après `docker info \| head` | `pipefail` et `head` | Lancer la fin à la main |
| TP5 | Stack `tp3` absente | Supprimée au TP3 | Redéployée avant de commencer |
| TP5 | Pas de SSH sur les VM | Non installé | Installé, connexion par clé uniquement |
| TP6 | `tp3_vote` revenu à 2 réplicas | `stack deploy` applique le fichier | Compris, laissé tel quel |

## 12. Écarts avec les sujets

Je les liste ici pour que le lecteur sache ce qui a été fait autrement que dans l'énoncé. Chaque dossier de TP a sa propre liste, plus détaillée.

- **Hyperviseur** : VirtualBox au lieu de VMware (TP1).
- **Version de Docker** : 29.10.1 sur mes nœuds, le sujet indique 29.9.2 (TP1, TP4, TP6).
- **TP2** : après `scale` à 1, j'ai utilisé `drain` pour déplacer la tâche, car elle était sur le manager. Pas de page nginx dans un navigateur à ce stade (pas encore de redirection de ports) : j'ai testé avec `curl`.
- **TP4** : snapshot de départ nommé `avant-installation` (celui de mon TP1) et non `pre-docker-swarm`. Stack de test légère (nginx + redis) plutôt qu'un service du TP3, pour économiser la mémoire. Jeton manager transmis par script sans l'afficher. Perte de quorum et retour arrière non exécutés, comme le sujet le déconseille.
- **TP5** : stack `tp3` redéployée avant de commencer. SSH par clé plutôt que mot de passe root. Pages vues sur `localhost:8080` (redirection de port). **Rollback automatique en cas d'échec non testé**, seulement le rollback manuel demandé.
- **TP6** : fichier Compose modifié par script (perl) avec sauvegarde au lieu de `nano`. `docker exec` sans terminal interactif. Vote de test par `curl`. Retour arrière décrit, non exécuté. Le mot de passe de labo `postgres` est visible sur quelques captures d'avant migration (02, 03, 05, 06) ; aucune capture d'après migration ne le montre.

## 13. Limites du cluster tel que je l'ai monté

Je préfère les écrire plutôt que de laisser croire que c'est prêt pour la production.

- **Un seul hôte physique.** Mes cinq « machines » sont des VM sur le même PC : une panne de l'hôte les emporte toutes. Ce cluster montre des mécanismes, pas une vraie tolérance aux pannes matérielles.
- **La base est un point faible.** `tp3_db` est liée à DOCKER1 (label) et à un volume local. Si DOCKER1 tombe, la base est indisponible, et DOCKER1 est aussi le leader.
- **Pas de registre d'images.** Au TP5, j'ai distribué l'image avec `save` / `scp` / `load`. Cela ne tient pas à l'échelle.
- **Réseau overlay non chiffré.** C'est le comportement par défaut ; je n'ai pas activé IPsec.
- **Perte de quorum jamais éprouvée.** Je n'ai arrêté qu'un manager sur trois.
- **Mot de passe de labo.** Le secret contient `postgres`, valeur du sujet, pas un vrai mot de passe. La rotation (nouveau secret, mise à jour du service, `ALTER ROLE` dans PostgreSQL) n'est pas faite.

## 14. Contenu du dépôt et sécurité

```
docker-swarm-tp/
├── README.md                       ce compte rendu
├── notes-cours/                    fiche de révision du cours
├── TP1-docker-swarm/               README, scripts/, captures/, preuves/
├── TP2-docker-swarm-resilience/    README, scripts/, captures/
├── TP3-docker-stack-vote/          README, compose.yml, scripts/, captures/
├── TP4-docker-swarm-managers/      README, stack-test.yml, scripts/, captures/
├── TP5-docker-swarm-rolling-update/ README, scripts/ (dont compose.yml), captures/
└── TP6-docker-swarm-secrets/       README, compose.yml, compose.avant-tp6.yml, scripts/, captures/
```

Au total, 80 captures d'écran (console de DOCKER1 et navigateur) et les scripts qui ont produit les résultats. Les scripts font référence à `/mnt/...` parce que l'ISO est monté sur `/mnt` dans les VM.

**Sécurité du dépôt.** Aucun jeton de jointure Swarm, aucune clé privée, aucun mot de passe réel. Les captures n'en montrent pas : les endroits où un jeton aurait pu apparaître ont été évités ou recadrés. Le seul mot de passe visible est le mot de passe de labo `postgres` du sujet.
