# TP3 – Déployer une application multi-tiers avec Docker Stack

Anouer OUERGHI – M2 IW

## Ce qu'il fallait faire
Déployer sur mon cluster Swarm l'application de vote de Docker (« Cats vs Dogs ») avec `docker stack deploy`. Elle est faite de 5 services : `vote` (interface de vote), `redis` (file d'attente des votes), `worker` (récupère les votes dans Redis et les écrit en base), `db` (PostgreSQL) et `result` (page de résultats). Ensuite : vérifier services, tâches, réseaux et volume, tester les deux pages web, mettre `vote` à l'échelle, et nettoyer sans supprimer le volume.

Le fichier [`compose.yml`](compose.yml) est celui du sujet, sans modification. Le mot de passe PostgreSQL (`postgres`) est celui du sujet : c'est du labo, jamais à réutiliser en production. Les scripts dans `scripts/` regroupent les commandes de chaque partie (je les ai montés dans la VM avec un ISO, pas de copier-coller possible dans la console).

## Déroulé

### I. État initial du cluster
```bash
docker info --format '{{.Swarm.LocalNodeState}}'   # active
docker node ls
docker service ls
docker stack ls
```
Swarm est `active`, les 3 nœuds sont `Ready/Active` (DOCKER1 leader), aucun service ni aucune stack, et rien n'écoute sur 8080/8081 (j'ai vérifié avec `ss -ltn`). Je pouvais donc continuer.

![État initial](captures/01-etat-initial-cluster.jpg)

### II à V. Répertoire, label du nœud et vérification du fichier
J'ai créé `/opt/tp3-swarm` avec le `compose.yml`, puis ajouté le label qui sert à fixer PostgreSQL sur DOCKER1 :
```bash
docker node update --label-add tp3.db=true DOCKER1
docker node inspect DOCKER1 --format '{{json .Spec.Labels}}'   # {"tp3.db":"true"}
docker compose config --quiet
```
Le label est bien là. `docker compose config` dit que le fichier est valide, avec un avertissement : `deploy.placement` n'est interprété que par le planificateur Swarm. C'est cohérent avec ce que dit le sujet : `compose config` ne garantit pas que tout passe avec `stack deploy`, et ici l'option n'a de sens que dans Swarm.

![Label et validation](captures/02-label-db-et-verif-compose.jpg)

### VI. Déploiement de la stack
```bash
docker stack deploy --compose-file compose.yml tp3
docker stack services tp3
docker stack ps tp3
```
La commande crée les 2 réseaux (`tp3_frontend`, `tp3_backend`) et les 5 services, puis Swarm télécharge les images. Après convergence, tout est en `Running` :

| Service | Réplicas | Nœud(s) |
|---------|----------|---------|
| tp3_db | 1/1 | DOCKER1 (imposé par le label) |
| tp3_redis | 1/1 | DOCKER2 |
| tp3_result | 1/1 | DOCKER3 |
| tp3_vote | 2/2 | DOCKER2 et DOCKER1 |
| tp3_worker | 1/1 | DOCKER1 |

Le placement de `db` est le seul que j'ai imposé, le reste est décidé par Swarm.

![Services et tâches](captures/03-deploiement-stack-services-taches.jpg)

Réseaux et volume :
```bash
docker network ls --filter name=tp3
docker volume ls
docker volume inspect tp3_db-data
```
Les deux réseaux sont de type `overlay`, portée `swarm` (10.0.1.0/24 pour frontend, 10.0.2.0/24 pour backend). Le volume `tp3_db-data` est un volume `local` : il est stocké sur le disque de DOCKER1 (`/var/lib/docker/volumes/tp3_db-data/_data`), là où tourne PostgreSQL.

![Réseaux et volume](captures/04-reseaux-overlay-et-volume.jpg)

### VII. Test des deux interfaces web
Depuis DOCKER1, `curl -I` répond `200 OK` sur 8080 (gunicorn, la page de vote, qui pose un cookie `voter_id`) et sur 8081 (Express, la page de résultats).

![curl](captures/05-curl-vote-et-result.jpg)

Pour tester dans un navigateur sous Windows, j'ai ajouté deux redirections de ports dans le réseau NAT `Swarm-NAT` de VirtualBox : `127.0.0.1:8080 → 192.168.100.3:8080` et `127.0.0.1:8081 → 192.168.100.3:8081`.

![Redirections de ports](captures/06-redirection-ports-virtualbox.jpg)

Test fonctionnel : j'ai ouvert la page de vote, voté, puis regardé les résultats. J'ai voté « Cats » depuis un navigateur et « Dogs » depuis un autre (l'application ne compte qu'un vote par navigateur). La page de résultats affiche bien **2 votes, 50 % / 50 %**, donc toute la chaîne fonctionne (vote → redis → worker → PostgreSQL → result).

![Page de vote](captures/07-page-de-vote.jpg)
![Vote enregistré](captures/08-vote-enregistre.jpg)
![Résultats](captures/09-page-resultats.jpg)

En bas de la page de vote, « Processed by container ID » change d'un rechargement à l'autre (j'ai vu des identifiants différents) : les requêtes sont réparties entre les répliques de `vote`.

### VIII. Communication entre services
J'ai regardé la configuration des services avec `docker service inspect --pretty` :
- `tp3_vote` : un seul réseau (frontend), port 8080 publié en mode `ingress`.
- `tp3_worker` : **deux** réseaux, l'ID du réseau frontend et l'ID du backend (c'est lui qui fait le lien).
- `tp3_db` : réseau backend seulement, contrainte `node.labels.tp3.db == true`, volume `tp3_db-data` monté sur `/var/lib/postgresql/data`, aucun port publié.

![Inspect](captures/10-inspect-services-reseaux-placement.jpg)

Les services se joignent par leur nom (`redis`, `db`) grâce au DNS interne de Docker, pas par des adresses IP de tâches qui changent à chaque redémarrage.

### IX. Mise à l'échelle de `vote`
```bash
docker service scale tp3_vote=3
```
`tp3_vote` passe à **3/3**, la troisième réplique démarre sur DOCKER3 (une par nœud). Le `curl` sur le port 8080 répond toujours `200 OK`.

![Scale 3](captures/11-scale-vote-3.jpg)

Puis retour à deux répliques avec `docker service scale tp3_vote=2` : retour à 2/2, les répliques restantes sont sur DOCKER2 et DOCKER1.

![Scale 2](captures/12-scale-vote-2.jpg)

### Nettoyage
```bash
docker stack rm tp3
```
Services et réseaux de la stack sont supprimés. `docker stack ls` et `docker service ls` sont vides, et `docker volume ls` montre toujours `tp3_db-data` : supprimer la stack ne supprime pas le volume (donc les votes en base sont conservés). Il faudrait un `docker volume rm tp3_db-data` explicite pour l'effacer.

![Nettoyage](captures/13-nettoyage-volume-conserve.jpg)

## Réponses aux questions

**1. `docker compose up` vs `docker stack deploy` ?**
`docker compose up` lance des conteneurs sur **une seule machine**, avec le moteur Docker local. `docker stack deploy` envoie la description à un cluster Swarm (il faut un manager) : elle crée des **services** répartis sur plusieurs nœuds, avec réseaux overlay, réplicas, placement et redémarrage gérés par Swarm. Certaines options ne comptent que d'un côté : `deploy:` (replicas, placement) est lu par Swarm, alors que `build:` n'est pas pris en charge par `stack deploy`.

**2. Pourquoi cinq services séparés ?**
Chaque service a un rôle précis (interface de vote, file d'attente, traitement, base, résultats). On peut ainsi les mettre à l'échelle, mettre à jour, redémarrer ou remplacer indépendamment : par exemple multiplier `vote` sans toucher à la base. Et une panne dans un morceau n'emporte pas tout le reste.

**3. Pourquoi Redis et PostgreSQL ne sont-ils pas exposés aux clients ?**
Ils n'ont pas besoin d'être joints de l'extérieur : seuls `vote`, `worker` et `result` leur parlent, à l'intérieur des réseaux overlay. Ne pas publier de port réduit la surface d'attaque (surtout avec le mot de passe de labo `postgres`). Seuls 8080 et 8081 sont publiés.

**4. À quoi servent les réseaux overlay `frontend` et `backend` ?**
Ce sont des réseaux virtuels qui s'étendent sur tous les nœuds du cluster (VXLAN) : deux conteneurs sur des machines différentes communiquent comme s'ils étaient sur le même réseau, avec résolution DNS des noms de services. Ils servent aussi à **isoler** : `vote` (frontend) n'atteint pas PostgreSQL (backend). Seul `worker`, sur les deux, fait le pont.

**5. Pourquoi le volume PostgreSQL n'est-il pas répliqué sur les trois nœuds ?**
Un volume nommé avec le driver `local` vit sur le disque du nœud où tourne le conteneur. Swarm ne copie pas les données entre nœuds. Pour avoir les données partout, il faudrait un stockage partagé ou distribué (NFS, Ceph, etc.), ou de la réplication au niveau de PostgreSQL.

**6. Que se passe-t-il si DOCKER1 tombe alors que la base lui est réservée ?**
La contrainte `node.labels.tp3.db == true` ne permet de placer `db` que sur DOCKER1. Si DOCKER1 est indisponible, Swarm ne peut pas replanifier la tâche ailleurs : elle reste en attente (`pending`), la base est donc indisponible, et les résultats/votes ne s'enregistrent plus tant que DOCKER1 n'est pas revenu. De plus, dans mon cluster DOCKER1 est aussi mon seul manager : je perdrais aussi l'administration du cluster. C'est la « concession » dont parle le sujet.

**7. Supprimer une stack vs supprimer un volume ?**
`docker stack rm` supprime les services et les réseaux de la stack, mais pas les volumes nommés : ils restent sur le disque, avec les données (je l'ai vérifié, `tp3_db-data` est toujours là). Supprimer un volume (`docker volume rm`) efface définitivement les données qu'il contient, et seulement si plus aucun conteneur ne l'utilise.

**8. Pourquoi passer `vote` à 3 répliques ne rend-il pas toute l'application hautement disponible ?**
Seul le service `vote` est redondant. `redis`, `worker`, `result` et surtout `db` n'ont qu'une réplique, et la base est attachée à DOCKER1 avec un stockage local. Une panne de DOCKER1 ou de ces services coupe l'application même avec 10 répliques de `vote`. Il y a aussi un seul manager.

**9. Pourquoi peut-on augmenter le nombre de répliques d'une interface web ?**
Parce qu'elle est **sans état** (stateless) : chaque réplique fait le même travail et ne garde pas de données locales importantes (ici, le vote est envoyé à Redis). N'importe quelle réplique peut donc répondre à n'importe quelle requête, et le routing mesh répartit la charge. Une base de données avec état, elle, ne se multiplie pas comme ça.

**10. Répliques souhaitées vs tâches réellement `Running` ?**
Les répliques souhaitées sont l'état désiré déclaré (`replicas: 2`). Les tâches `Running` sont ce qui tourne réellement. Pendant un déploiement, une panne ou un démarrage, les deux peuvent différer (par exemple `2/3`) ; Swarm travaille en continu pour que le nombre de tâches `Running` rejoigne l'état désiré. Je l'ai vu au TP2 avec un `2/1` temporaire après l'arrêt de DOCKER2.

**11. Rôle du routage `ingress` quand le port est publié ?**
Le routing mesh ouvre le port publié (8080, 8081) sur **tous** les nœuds du cluster, même ceux qui n'ont pas de tâche du service. Un nœud qui reçoit la requête la transmet à une tâche saine du service, où qu'elle soit, et répartit la charge entre les répliques. On peut donc contacter n'importe quelle IP du cluster : j'ai testé sur 192.168.100.3.

## Ce que j'ai retenu
- Une stack = un fichier qui décrit tout, déployé d'un coup sur le cluster ; je comprends mieux la différence avec Compose simple.
- Deux réseaux overlay pour séparer ce qui est exposé de ce qui est sensible, avec `worker` comme passerelle.
- La haute disponibilité demande plus que des réplicas : la base reste le point faible dans ce TP.
- `stack rm` ne supprime pas les volumes.

## Difficultés
- Pas de copier-coller dans les VM, donc commandes regroupées en scripts, montés par ISO.
- Pour voir les pages dans un navigateur Windows, il a fallu ajouter des redirections de ports dans le réseau NAT de VirtualBox.
