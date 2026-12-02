# TP5 – Mise à jour des services (rolling update et rollback)

Anouer OUERGHI – M2 IW

## Ce qu'il fallait faire
Personnaliser l'application Voting App (un bandeau « VERSION 2.0 » dans la page de vote), construire l'image `votingapp_vote:2.0`, la distribuer à la main sur les nœuds, puis mettre à jour le service `tp3_vote` par **rolling update** (un réplica à la fois, 10 s de délai, 30 s de surveillance, rollback automatique en cas d'échec, ordre `stop-first`). Enfin, valider l'interface V2 et revenir en arrière avec `docker service rollback`.

Comme pour les TP précédents, je n'ai pas de copier-coller dans la console des VM : les commandes sont regroupées dans des scripts que je monte avec un ISO. Sur l'ISO ils portent des noms d'une lettre (plus simples à taper), je garde cette lettre en préfixe dans `scripts/`. Les scripts affichent chaque commande (`$ commande`) avant son résultat, c'est ce qu'on voit sur les captures.

## Déroulé

### 0. Remise en place de l'environnement
Le sujet part du principe que la stack `tp3` tourne avec 3 réplicas pour `tp3_vote`. Or je l'avais supprimée à la fin du TP3 (et le TP4 ne l'a pas redéployée). Avant de commencer, j'ai donc :

- redéployé la stack avec le `compose.yml` du TP3 (étiquette `tp3.db=true` sur DOCKER1 pour la base), puis `docker service scale tp3_vote=3` : le fichier Compose en prévoit 2, le TP en demande 3 ;
- installé un serveur SSH sur DOCKER2 à DOCKER5 et un client SSH + Git sur DOCKER1 : les VM n'en avaient pas (et le sujet demande des `ssh` / `scp` depuis DOCKER1).

![stack tp3 remise en place](captures/00-remise-en-place-stack-tp3.jpg)

Pour SSH j'ai choisi une **clé** plutôt qu'un mot de passe root : `PermitRootLogin prohibit-password` et `PasswordAuthentication no` sur les nœuds. C'est un peu différent du sujet (« saisie du mot de passe ») mais c'est plus propre : pas de mot de passe root à créer, et la connexion se fait sans interaction, donc utilisable dans des scripts. La clé est une clé de labo, elle reste sur mon PC et sur DOCKER1 et n'est évidemment pas dans ce dépôt.

![ssh vers les 4 autres nœuds](captures/01-ssh-docker1-vers-noeuds.jpg)

Les quatre `ssh root@… hostname` renvoient bien DOCKER2, DOCKER3, DOCKER4, DOCKER5.

### I. Préparer l'image personnalisée

**Répertoire de travail, Git, clone.** `/opt/tp5-votingapp` sur DOCKER1, Git 2.39.5, puis `git clone https://github.com/dockersamples/example-voting-app.git source`. Le dépôt contient un dossier par composant (`vote`, `result`, `worker`, `seed-data`…) ainsi que plusieurs fichiers Compose. L'application qui m'intéresse est `source/vote` : `app.py` (le code Flask), `Dockerfile`, `requirements.txt`, `static/` et `templates/`.

![clone et arborescence](captures/02-git-clone-et-arborescence.jpg)

**Le template.** `templates/index.html` est le gabarit Jinja2 de la page. Le titre « Cats vs Dogs! » est un `<h3>` placé dans `<div id="content-container-center">` (ligne 15). C'est ce `div` qui sert de repère pour le bandeau.

![template et repérage](captures/03-template-index-html-et-repere.jpg)

**Le bandeau.** J'ai inséré le bandeau demandé juste après `<div id="content-container-center">`, avec un `perl -0pi` (le script ne le fait qu'une fois : s'il détecte déjà « VERSION 2.0 », il ne touche à rien). Le `grep -n -A 2 -B 1 "VERSION 2.0"` confirme : le bandeau est en ligne 16, entre le `div` (ligne 15) et le `<h3>` (ligne 17). Seul le visuel change, pas la logique de l'application.

**Le Dockerfile.** Ce que j'y repère :

| Élément | Dans le Dockerfile |
|---|---|
| Image de base | `python:3.11-slim` (stage `base`) |
| Répertoire de travail | `WORKDIR /usr/local/app` |
| Dépendances Python | `COPY requirements.txt` puis `RUN pip install --no-cache-dir -r requirements.txt` |
| Copie du code | `COPY . .` dans le stage `final` |
| Port exposé | `EXPOSE 80` |
| Démarrage | `gunicorn app:app -b 0.0.0.0:80 --log-file - --access-logfile - --workers 4 --keep-alive 0` |

Il y a trois stages : `base` (image Python, installation de `curl` pour le healthcheck, dépendances), `dev` (avec `watchdog` et Flask en mode développement) et `final` (pour la production, avec gunicorn). On construira le stage `final`, pas `dev`.

![bandeau ajouté et Dockerfile](captures/04-bandeau-ajoute-et-dockerfile.jpg)

### II. Construire l'image

```bash
docker build --target final -t votingapp_vote:2.0 /opt/tp5-votingapp/source/vote
docker image ls votingapp_vote
```

`--target final` choisit le stage de production, `-t` donne le nom et le tag, et le dernier argument est le contexte de build (le dossier qui contient le Dockerfile). La construction a pris environ 46 s. L'image apparaît en `votingapp_vote:2.0`, 243 Mo sur disque (59,1 Mo de contenu compressé).

![docker build](captures/05-docker-build-image-2-0.jpg)

### III. Distribuer l'image sur les nœuds
Une image construite sur DOCKER1 n'existe que dans le stockage local de DOCKER1 : Swarm ne la transmet pas aux autres nœuds, et comme elle n'est dans aucun registre, un nœud qui devrait la lancer n'aurait pas où la télécharger. Je la distribue donc à la main :

```bash
docker save votingapp_vote:2.0 -o /opt/tp5-votingapp/votingapp_vote_2.0.tar      # archive de 57 Mo
scp -q /opt/tp5-votingapp/votingapp_vote_2.0.tar root@192.168.100.X:/opt/          # X = 4, 5, 6, 7
ssh root@192.168.100.X "docker load -i /opt/votingapp_vote_2.0.tar"
```

Les quatre nœuds répondent `Loaded image: votingapp_vote:2.0`.

![save, scp, load](captures/06-save-scp-load-sur-4-noeuds.jpg)

### IV. Préparer le rolling update

**État du cluster et du service.** Les 5 nœuds sont `Ready/Active` (DOCKER1 `Leader`, DOCKER4 et DOCKER5 `Reachable`). `tp3_vote` a 3 réplicas `Running`, un sur DOCKER5, un sur DOCKER3 et un sur DOCKER2, avec l'image `dockersamples/examplevotingapp_vote:latest`.

La configuration de mise à jour **par défaut** du service (je n'avais rien réglé) :

| Paramètre | Valeur actuelle |
|---|---|
| Réplicas | 3 |
| Parallélisme | 1 |
| Délai entre deux mises à jour | pas indiqué (donc 0) |
| Action en cas d'échec | `pause` |
| Durée de surveillance | 5 s (`5000000000` ns) |
| Ordre | `stop-first` |

La sortie de la commande est trop large pour ma fenêtre de VM, ce qui coupe la partie `RollbackConfig` ; ce qui reste visible (`pause`, 5 s, `stop-first`) correspond au même profil.

![état avant update](captures/07-etat-avant-update-image-et-config.jpg)

**Ressources.** `docker stats --no-stream` montre qu'un conteneur `vote` consomme environ 96 Mio de RAM sur 1,92 Gio (≈ 5 %), et les nœuds ont donc largement de la marge. Les autres conteneurs de la stack (db, result, redis, worker) sont plus légers. Avec `stop-first` ça ne pose aucun problème, et même avec `start-first` il n'y aurait pas de souci de mémoire ici.

![ressources](captures/08-ressources-docker1-et-noeuds.jpg)

**Page avant mise à jour.** Dans le navigateur de mon PC (via la redirection de port `127.0.0.1:8080 → 192.168.100.3:8080` ajoutée au TP3), la page V1 s'affiche sans bandeau.

![V1 avant update](captures/09-navigateur-v1-avant-update.jpg)

### V. Lancer le rolling update

```bash
docker service update \
  --image votingapp_vote:2.0 \
  --update-parallelism 1 \
  --update-delay 10s \
  --update-monitor 30s \
  --update-failure-action rollback \
  --update-order stop-first \
  tp3_vote
```

- `--update-parallelism 1` : on remplace les tâches une par une ;
- `--update-delay 10s` : 10 s d'attente entre deux remplacements ;
- `--update-monitor 30s` : après chaque remplacement, Swarm surveille la nouvelle tâche 30 s ; si elle plante pendant ce temps, c'est un échec ;
- `--update-failure-action rollback` : en cas d'échec, Swarm restaure tout seul l'ancienne configuration (la valeur par défaut `pause` s'arrête simplement et attend un humain) ;
- `--update-order stop-first` : l'ancienne tâche est arrêtée avant de démarrer la nouvelle (une brève baisse de capacité, mais pas de ressources en double).

En cours de route, la progression affichée est « 1 out of 3 tasks » : la première tâche est `running`, la deuxième est en `ready`, la troisième n'a pas commencé.

![update en cours](captures/10-rolling-update-en-cours.jpg)

La commande se termine par `verify: Service tp3_vote converged`, après environ une minute et demie (3 remplacements avec le délai de 10 s et la surveillance de 30 s). Les trois tâches de l'ancienne version sont passées en `Shutdown` (elles restent dans l'historique), les trois nouvelles sont `Running` avec l'image `votingapp_vote:2.0`, et le service est bien configuré avec cette image.

Un détail que je n'attendais pas : la troisième tâche n'est pas revenue sur DOCKER2 mais sur **DOCKER4** (nouveau placement). Swarm replanifie une tâche créée de zéro, il ne la « colle » pas au nœud de l'ancienne. Les tâches se trouvent maintenant sur DOCKER5, DOCKER3 et DOCKER4.

![update terminé](captures/11-rolling-update-termine-service-ps.jpg)

`docker service inspect` confirme que la configuration a été prise en compte (délai de 10 s, `rollback`, surveillance 30 s) et `curl http://192.168.100.3:8080 | grep` retrouve le bandeau dans le HTML servi, avec un `200 OK` de gunicorn.

![configuration et curl](captures/12-config-update-et-curl-bandeau.jpg)

### VI. Valider la V2 dans le navigateur
La page affiche le bandeau bleu « VERSION 2.0 – TP5 | Rolling Update Docker Swarm » au-dessus du titre, avec les deux choix Cats et Dogs.

![V2 avec bandeau](captures/13-navigateur-v2-bandeau.jpg)

Je clique sur « Cats » : le vote est pris en compte (la coche apparaît et l'autre bouton est grisé). Le formulaire fonctionne donc toujours. L'identifiant de conteneur en bas de page a changé par rapport à la page précédente : c'est le routage de Swarm qui m'a envoyé sur un autre réplica, ce qui confirme que plusieurs tâches V2 répondent.

![vote enregistré en V2](captures/14-navigateur-v2-vote-enregistre.jpg)

Ce vote est resté dans la base PostgreSQL (le volume `db-data` n'est pas touché par le rolling update ni par le rollback).

### VII. Rollback

```bash
docker service rollback tp3_vote
```

Swarm indique `rollback: manually requested rollback` et « rolling back update : 3 out of 3 tasks », puis `Service tp3_vote converged`. Ensuite :

- l'image du service est de nouveau `dockersamples/examplevotingapp_vote:latest` (avec son empreinte `sha256`) ;
- `docker service ps` : 3 tâches `Running` sur l'image d'origine (DOCKER5, DOCKER3, DOCKER2) ; toutes les tâches V2 sont `Shutdown`, et les tâches du tout premier déploiement aussi : l'historique montre donc les trois générations ;
- `curl … | grep -c "VERSION 2.0"` renvoie **0** : plus de bandeau.

Le rollback a été nettement plus rapide que la mise à jour : les trois tâches ont été remplacées en moins d'une minute, sans les 10 s + 30 s par tâche. Je suppose que c'est parce que le rollback applique la configuration d'update d'**avant** ma commande (donc sans délai ni surveillance de 30 s), mais je ne l'ai pas vérifié.

![rollback](captures/15-rollback-image-ps-curl.jpg)

Dans le navigateur, la page revient à la V1, sans le bandeau.

![V1 restaurée](captures/16-navigateur-v1-restaure.jpg)

Le fichier Compose n'a jamais été modifié pendant tout le TP (voir plus bas).

## Docker Compose et Docker Swarm
`docker service update` modifie directement le service dans le cluster ; le fichier Compose, lui, reste tel quel. Après un update ou un rollback, **le cluster et le fichier peuvent donc diverger**. Ici, ça tombe bien : le service est revenu à l'image d'origine, qui est celle décrite par `compose.yml`. Mais si j'avais gardé la V2 et que je relançais plus tard `docker stack deploy -c compose.yml tp3`, Swarm remettrait l'ancienne image, car c'est ce que décrit le fichier. Pour garder la V2 durablement, il faudrait mettre à jour le fichier (image `votingapp_vote:2.0`, réglages `deploy.update_config`) et déployer la stack depuis ce fichier.

Un autre point : j'ai passé `tp3_vote` à 3 réplicas avec `docker service scale`, alors que `compose.yml` en prévoit 2. C'est le même cas de figure : un nouveau `stack deploy` ramènerait à 2.

## Questions de synthèse

1. **Rôle du Dockerfile.** C'est la recette de construction d'une image : image de base, dépendances, fichiers copiés, port, commande de démarrage. Avec le même Dockerfile et le même contexte, on obtient la même image.
2. **Image et conteneur.** L'image est un modèle en lecture seule (des couches empilées). Le conteneur est une instance en cours d'exécution de cette image, avec sa propre couche inscriptible. À partir d'une image on peut lancer autant de conteneurs qu'on veut.
3. **Pourquoi l'image n'est pas disponible partout.** Elle est stockée dans le stockage local du démon Docker qui l'a construite. Swarm orchestre des tâches mais ne copie pas les images d'un nœud à l'autre : chaque nœud va chercher l'image lui-même, dans son stockage local ou dans un registre. Mon image n'est dans aucun registre, donc un nœud qui ne l'aurait pas ne pourrait pas démarrer la tâche.
4. **`docker save` / `docker load`.** `save` exporte une image dans une archive `.tar` ; `load` recharge une image depuis une archive. Ça permet de transporter une image sans registre (c'est ce que j'ai fait avec `scp`).
5. **Pourquoi distribuer avant la mise à jour.** Pendant le rolling update, Swarm peut placer une tâche sur n'importe quel nœud. Si l'image n'y est pas, la tâche échoue (`No such image`) et, avec `--update-failure-action rollback`, la mise à jour est annulée. Distribuer d'abord évite ça.
6. **`--update-parallelism`.** Nombre de tâches mises à jour en même temps. À 1, on les remplace une par une, donc il reste toujours des réplicas de l'ancienne ou de la nouvelle version qui répondent. À 0, toutes en même temps.
7. **`start-first` et `stop-first`.** `start-first` démarre la nouvelle tâche avant d'arrêter l'ancienne : pas de coupure, mais temporairement plus de ressources utilisées. `stop-first` arrête l'ancienne avant de démarrer la nouvelle : moins gourmand, mais la capacité baisse brièvement (et si le service n'a qu'un réplica, il y a une coupure).
8. **`--update-monitor`.** Durée pendant laquelle Swarm surveille une tâche après sa mise à jour avant de la considérer comme réussie. Si elle plante pendant cette fenêtre, la mise à jour compte comme un échec et déclenche l'action choisie (`pause` ou `rollback`).
9. **`pause` et `rollback`.** `pause` arrête la mise à jour au milieu (certaines tâches en V2, d'autres en V1) et attend qu'un administrateur décide. `rollback` restaure tout seul la configuration précédente. `rollback` est préférable quand on veut du service sans intervention humaine, `pause` quand on veut investiguer l'état intermédiaire.
10. **`service update` et `stack deploy`.** `service update` modifie un seul service, directement dans le cluster. `stack deploy` applique un fichier Compose entier (tous les services, réseaux, volumes) : il crée ce qui manque et met à jour ce qui a changé dans le fichier.
11. **Pourquoi le fichier Compose n'est pas modifié.** Parce que Swarm ne connaît pas ce fichier une fois la stack déployée : il garde seulement l'état souhaité des services dans sa base Raft. `service update` agit sur cet état, pas sur un fichier du disque. Il faut donc mettre le fichier à jour soi-même.
12. **`docker service rollback`.** Elle remet le service dans la configuration qu'il avait avant la dernière mise à jour (image, paramètres), et Swarm recrée les tâches en conséquence.
13. **Pourquoi vérifier les tâches après un rollback.** Un rollback réussi côté commande ne garantit pas que les tâches tournent : il faut regarder que les 3 réplicas sont `Running`, qu'ils utilisent la bonne image et que les anciennes tâches sont `Shutdown`, puis tester l'application (c'est ce que font le `curl` et le navigateur ici).
14. **Quand préférer un registre.** Dès qu'il y a plus que quelques nœuds ou que le cluster évolue (ajout d'un nœud, replanification d'une tâche ailleurs) ; quand on a besoin de versions et de tags partagés par plusieurs équipes ou plusieurs environnements ; en intégration continue ; et pour la sécurité (contrôle d'accès, analyse de vulnérabilités). Ici, chaque nouvelle version impliquerait de refaire `save` + `scp` + `load` sur tous les nœuds, ce qui ne tient pas à l'échelle.

## Ce que j'en retiens
- Le rolling update remplace les tâches une par une et garde le service disponible ; les paramètres (`parallelism`, `delay`, `monitor`, `failure-action`, `order`) règlent le compromis entre vitesse, ressources et sécurité.
- Le rollback est simple, mais il agit sur la configuration du service, pas sur les images (qui restent sur les nœuds) ni sur les données (la base n'est pas touchée).
- Il faut toujours garder fichiers déclaratifs et cluster cohérents.
- Les tâches ne restent pas forcément sur le même nœud d'un déploiement à l'autre.

## Écarts avec le sujet (en toute transparence)
- **Stack tp3 redéployée** : elle avait été supprimée après le TP3, je l'ai remise en place avec 3 réplicas pour `tp3_vote` (le sujet la suppose déjà en place).
- **SSH par clé** : j'ai dû installer SSH sur les nœuds (absent des VM), avec connexion root par clé uniquement et pas de mot de passe, au lieu de la saisie de mot de passe du sujet. Aucune clé ni aucun mot de passe n'est dans le dépôt.
- **Version de Docker** : 29.10.1 sur mes nœuds (le sujet indique 29.9.2).
- **Accès au navigateur** : les captures de la page sont prises sur `http://localhost:8080` (redirection de port NAT du TP3 vers 192.168.100.3:8080), pas directement sur l'IP du réseau privé de VirtualBox, qui n'est pas joignable depuis Windows. C'est la même page, servie par le même service.
- **Commande `cat index.html`** : je l'ai faite en entier (capture 03, le début est coupé par la hauteur de la console), puis j'ai repéré la ligne qui m'intéresse avec `grep -n`.
- **Commandes sur plusieurs lignes** : le sujet les présente avec des `\`, mes scripts les mettent sur une seule ligne, c'est strictement la même commande.
- **Rollback automatique non testé** : je n'ai pas provoqué d'échec de mise à jour pour voir `--update-failure-action rollback` agir ; je n'ai testé que le rollback manuel demandé par le sujet.
- **Vote** : j'ai voté une fois « Cats » pendant la validation, ce vote reste dans la base.
- Le cluster est laissé avec la stack `tp3` en marche et `tp3_vote` sur l'image d'origine.

## Fichiers
- `compose.yml` (copie de celui du TP3, dans `scripts/`)
- `scripts/` : les scripts utilisés (lettre d'ISO en préfixe). Ils référencent `/mnt/...` parce que l'ISO est monté sur `/mnt` dans les VM.
  - `a-remettre-stack-tp3.sh`, `b-ssh-serveur-noeuds-2-a-5.sh`, `c-ssh-client-docker1.sh` : préparation
  - `d-cloner-code-source.sh`, `e-voir-template.sh`, `f-ajouter-bandeau-et-dockerfile.sh` : code source et bandeau
  - `g-build-image-2.0.sh`, `h-distribuer-image.sh` : image et distribution
  - `i-etat-avant-update.sh`, `j-ressources-noeuds.sh`, `k-rolling-update.sh`, `l-verifier-v2.sh`, `m-rollback.sh` : mise à jour et retour arrière
- `captures/` : 17 captures (console de DOCKER1 et navigateur), aucune ne montre de secret.
