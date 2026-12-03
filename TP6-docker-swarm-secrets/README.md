# TP6 – Gestion des secrets avec Docker Swarm

Anouer OUERGHI – M2 IW

## Ce qu'il fallait faire
Dans la stack `tp3` (Voting App), le mot de passe de PostgreSQL est écrit en clair dans `compose.yml`. Il fallait :

1. auditer cette configuration et repérer ce qui est exposé ;
2. créer un **secret Docker Swarm** pour ce mot de passe, le tester avec un petit service jetable ;
3. modifier la stack pour que `tp3_db` lise son mot de passe dans le secret (`POSTGRES_PASSWORD_FILE`), **sans perdre les données** (donc sans toucher au volume `tp3_db-data` ni supprimer la stack) ;
4. vérifier que tout fonctionne (base, worker, vote, résultats, données précédentes).

Comme pour les TP précédents, les commandes sont regroupées dans des scripts que je monte dans la VM avec un ISO (pas de copier-coller dans la console). Sur l'ISO ils portent des noms d'une lettre ; je garde cette lettre en préfixe dans `scripts/`. Chaque commande s'affiche (`$ commande`) avant son résultat.

**À propos du mot de passe.** Le mot de passe utilisé est celui du **laboratoire** (la valeur par défaut `postgres`, déjà visible depuis le TP3 dans le `compose.yml` publié). Ce n'est pas un mot de passe réel et il n'est utilisé nulle part ailleurs. Dans la partie VII (stack migrée), je n'affiche volontairement pas son contenu.

## Déroulé

### I. Audit de la configuration existante

**Le fichier Compose.** Le service PostgreSQL est `db` (image `postgres:15-alpine`). Il porte deux variables d'environnement d'authentification, `POSTGRES_USER` et **`POSTGRES_PASSWORD` en clair**. Il monte le volume `db-data` (qui devient `tp3_db-data` dans la stack `tp3`) dans `/var/lib/postgresql/data`, il est sur le réseau `backend` et épinglé sur DOCKER1 par l'étiquette `tp3.db == true`. Les services qui parlent à la base sont ceux du réseau `backend` : `worker` (qui écrit les votes) et `result` (qui lit les résultats) ; `vote` et `redis` sont sur `frontend` et n'y accèdent pas directement.

![compose, première partie](captures/01-audit-compose-debut.jpg)
![compose, seconde partie](captures/02-audit-compose-fin.jpg)

**La configuration du service.** `docker service inspect tp3_db --format '{{json …Env}}'` affiche `["POSTGRES_PASSWORD=postgres","POSTGRES_USER=postgres"]`. Le mot de passe est donc lisible **par n'importe quelle personne qui peut interroger le cluster**, sans même ouvrir le fichier Compose.

![env en clair](captures/03-audit-env-expose-en-clair-et-donnees-initiales.jpg)

Cette capture montre aussi l'état de départ : la stack tourne, le volume `tp3_db-data` existe, et la base contient **3 votes** (2 pour `a` = Cats, 1 pour `b` = Dogs). C'est la référence pour vérifier à la fin que rien n'a été perdu.

Réponses aux questions de l'audit :
- **Où sont stockées les variables d'environnement du service ?** Dans la spécification du service (`Spec.TaskTemplate.ContainerSpec.Env`), qui vit dans la base Raft des managers. Elles sont aussi dans l'environnement du conteneur en cours d'exécution et dans le fichier Compose.
- **Qui peut consulter la configuration ?** Toute personne qui a accès à l'API Docker d'un manager (en pratique root, ou membre du groupe `docker`). Pas besoin d'être dans le conteneur.
- **Variable d'environnement et secret ?** La variable est stockée et affichée en clair dans la configuration du service ; le secret est une donnée gérée à part par Swarm, **absente de la spécification du service** (le service ne contient qu'une référence), chiffrée dans le Raft, et fournie uniquement aux tâches autorisées, sous forme de fichier.

### II. Découvrir les Docker Secrets
`docker info --format '{{.Swarm.LocalNodeState}}'` répond `active`, et `docker secret ls` est vide : aucun secret n'existe encore.

### III. Créer le secret
```bash
umask 077
printf '%s' '<mot de passe de labo>' > /root/tp6_db_password.txt
chmod 600 /root/tp6_db_password.txt
docker secret create tp6_db_password /root/tp6_db_password.txt
docker secret ls
docker secret inspect tp6_db_password
shred -u /root/tp6_db_password.txt
```
- Le fichier temporaire est créé en `-rw-------` (600) et fait **8 octets** : juste le mot de passe, sans retour à la ligne (c'est pour ça que le sujet utilise `printf '%s'` et pas `echo`).
- `docker secret create` renvoie l'identifiant du secret, et `docker secret ls` le liste avec sa date de création.
- `docker secret inspect` n'affiche que des **métadonnées** (ID, version, dates, nom, étiquettes) : aucun moyen de relire la valeur par cette commande.
- `shred -u` écrase puis supprime le fichier, et `ls` confirme qu'il n'existe plus. Comme le dit le sujet, ce n'est pas une garantie d'effacement physique (SSD, systèmes de fichiers à copie sur écriture), mais c'est une précaution raisonnable : la valeur ne doit rester que dans Swarm.

![création du secret](captures/04-creation-secret-et-shred.jpg)

### IV. Utiliser le secret dans un service de test
```bash
docker service create --name tp6_secret_test --secret tp6_db_password alpine:latest sh -c 'sleep 3600'
```
La tâche a été planifiée sur **DOCKER5**. Je suis donc allé voir sur ce nœud (en SSH depuis DOCKER1, grâce à la clé du TP5) :
- `docker ps` y montre le conteneur ;
- `ls -l /run/secrets/` : un fichier `tp6_db_password`, propriétaire root, droits `-r--r--r--` (0444), 8 octets ;
- `cat /run/secrets/tp6_db_password` affiche le mot de passe de labo (c'est la démonstration demandée) ;
- le secret n'apparaît **pas** dans la spécification du service : `Args` ne contient que `sh -c "sleep 3600"`, et `Secrets` ne contient qu'une référence (nom, ID du secret, UID 0 / GID 0, mode 292 en décimal, c'est-à-dire 0444 en octal).

C'est exactement le point théorique : le contenu n'est jamais injecté dans la ligne de commande ni dans l'environnement, il est monté comme un fichier.

![service de test](captures/05-service-test-secret-dans-conteneur.jpg)

Je n'ai pas pu faire `docker exec -it … sh` comme dans le sujet : mon intermédiaire est un script non interactif, donc j'ai lancé les commandes directement avec `docker exec <conteneur> commande`, ce qui revient au même.

Le service de test est ensuite supprimé (`docker service rm tp6_secret_test`) ; le secret, lui, reste.

### V. Préparer la migration PostgreSQL
- `docker volume inspect tp3_db-data` : le volume existe, driver `local`, **créé le 2 décembre (au TP3)**. Ce n'est pas un volume neuf : il contient une base déjà initialisée, qui a traversé les TP3, TP4 et TP5.
- `docker service ps tp3_db` : une tâche `Running` sur DOCKER1 (avec l'historique des précédentes).
- Le mot de passe actuel (`POSTGRES_PASSWORD`) est celui qui est dans le secret : même valeur de labo, même longueur (8 octets vus au point IV). Je ne peux pas relire un secret avec `docker secret inspect`, donc la comparaison s'appuie sur la valeur que j'ai moi-même écrite dans le fichier et relue dans le conteneur de test.

![nettoyage et préparation](captures/06-nettoyage-test-et-preparation-migration.jpg)

**Le piège du sujet.** L'image officielle PostgreSQL ne lit `POSTGRES_PASSWORD` / `POSTGRES_PASSWORD_FILE` que pour **initialiser un répertoire de données vide**. Ici le volume est déjà initialisé : changer cette variable ne change pas le mot de passe du rôle `postgres` déjà enregistré dans la base. C'est pour ça que j'ai gardé **exactement la même valeur** dans le secret : la migration change *où* le conteneur trouve le mot de passe, pas le mot de passe lui-même. Je n'ai ni supprimé le volume ni supprimé la stack.

Avant de migrer, je note l'état côté navigateur : la page de résultats affiche 3 votes (67 % / 33 %).

![résultats avant](captures/07-navigateur-resultats-avant-migration.jpg)

### VI. Modifier la stack
Dans le sujet on édite le fichier avec `nano` ; moi je l'ai modifié par script (`perl`), après avoir fait une **copie de sauvegarde** `compose.yml.avant-tp6` pour pouvoir revenir en arrière. Le `diff` montre exactement les trois changements demandés :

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

![diff du compose](captures/08-modification-compose-diff.jpg)

Les deux versions sont dans ce dossier : `compose.avant-tp6.yml` et `compose.yml` (après).

`external: true` veut dire que le secret n'est pas créé par la stack : il existe déjà dans Swarm (je l'ai créé avec `docker secret create`) et le fichier Compose ne fait que s'y référer. Conséquence : `docker stack rm` ne le supprimerait pas.

### VII. Déployer et vérifier

**Syntaxe.** `docker compose -f … config --quiet` répond « syntaxe OK » ; son seul avertissement (`deploy.placement` n'est pris en compte que par Swarm) est normal pour un fichier destiné à Swarm. La sortie complète de `config` montre bien le secret relié au service `db` avec la cible `/run/secrets/tp6_db_password`. (Détail : `config` affiche le volume sous le nom `tp3-swarm_db-data` car il déduit un nom de projet du dossier `tp3-swarm` ; `docker stack deploy … tp3` utilise lui `tp3_db-data`, qui est le volume réel. Ça n'a pas d'incidence ici.)

**Déploiement.** `docker stack deploy -c /opt/tp3-swarm/compose.yml tp3` met à jour les services. `tp3_db` a été recréé : une **nouvelle tâche** démarre sur DOCKER1 (même nœud, car épinglé par l'étiquette) avec le **même volume**, et l'ancienne passe en `Shutdown`.

![config et deploy](captures/09-compose-config-et-stack-deploy.jpg)

Ensuite, `docker stack services tp3` montre tous les services en état nominal, **sauf un changement que je n'avais pas vu venir : `tp3_vote` est repassé de 3/3 à 2/2.** C'est la conséquence directe de ce que j'avais écrit au TP5 : j'avais mis `tp3_vote` à 3 réplicas avec `docker service scale`, mais `compose.yml` en prévoit 2 ; un `stack deploy` applique donc l'état du fichier. C'est une illustration concrète de la dérive entre le fichier déclaratif et le cluster.

![stack déployée](captures/10-stack-deployee-services-et-tp3-db.jpg)

**Dans le conteneur PostgreSQL** (sur DOCKER1) :
- `ls -l /run/secrets/` : le fichier `tp6_db_password` est présent (root, 0444, 8 octets). Je n'affiche pas son contenu.
- `docker service inspect tp3_db --format '{{json …Env}}'` renvoie maintenant `["POSTGRES_PASSWORD_FILE=/run/secrets/tp6_db_password","POSTGRES_USER=postgres"]` : **il n'y a plus de mot de passe dans l'environnement du service**, seulement le chemin du fichier.
- La section `Secrets` du service ne contient qu'une référence.
- Les **données sont intactes** : `select vote, count(*) from votes group by vote` renvoie toujours `a = 2` et `b = 1`.
- Dans les journaux, on voit l'arrêt propre de l'ancienne base (« database system is shut down ») puis le redémarrage de la nouvelle (« database system is ready to accept connections »). Le worker a perdu sa connexion pendant le redémarrage (« terminating connection due to administrator command »), a planté, et Swarm l'a relancé (politique de redémarrage `any`) : on voit ensuite « Connected to db », « Found redis ». C'est un comportement normal, mais il faut s'attendre à quelques secondes de coupure à chaque redémarrage de la base.

![vérification du secret et des données](captures/11-apres-migration-secret-monte-env-sans-mdp-donnees-intactes.jpg)

**Test applicatif.** Les pages de vote (8080) et de résultats (8081) répondent `HTTP 200`. J'ai ajouté un vote de test « Dogs » avec `curl` en tant que nouveau votant (sans cookie, sinon l'application l'attribue au même votant) : le compteur de `b` passe de 1 à 2. Toute la chaîne fonctionne donc : vote → Redis → worker → PostgreSQL, avec le mot de passe lu depuis le secret.

![HTTP 200 et vote de test](captures/12-http-200-et-vote-de-test.jpg)

Dans le navigateur, la page de résultats affiche maintenant **4 votes, 50 % / 50 %** (contre 3 votes avant), et la page de vote s'affiche normalement.

![résultats après](captures/13-navigateur-resultats-apres-migration.jpg)
![vote après](captures/14-navigateur-vote-apres-migration.jpg)

### Retour arrière (décrit, non exécuté)
Je n'en ai pas eu besoin, mais le chemin existe : `cp /opt/tp3-swarm/compose.yml.avant-tp6 /opt/tp3-swarm/compose.yml` puis `docker stack deploy -c /opt/tp3-swarm/compose.yml tp3` (remet `POSTGRES_PASSWORD` en variable). Le volume n'est jamais touché, donc les données restent. Il faut en revanche ne **pas** supprimer le secret tant qu'un service l'utilise (Swarm refuse de toute façon de supprimer un secret en cours d'utilisation) et, dans le cas d'un retour arrière complet, ne le supprimer qu'après avoir redéployé la version sans secret.

## Questions de synthèse

1. **Rôle des Docker Secrets.** Stocker et distribuer des données sensibles (mots de passe, clés, certificats) aux seuls services qui en ont besoin, sans les mettre dans l'image, dans le fichier Compose ni dans les variables d'environnement.
2. **Pourquoi pas de mot de passe en clair dans le Compose.** Le fichier est copié, partagé, versionné (Git), lu par plusieurs administrateurs, et le mot de passe y reste indéfiniment. Il se retrouve aussi dans la configuration du service, comme on l'a vu avec `docker service inspect` : toute fuite du fichier ou de l'accès à l'API le révèle.
3. **Où sont montés les secrets.** Dans `/run/secrets/<nom du secret>` par défaut, sous forme de fichiers (système de fichiers en mémoire). Dans mon test : `/run/secrets/tp6_db_password`.
4. **Accessible à tous les services de la stack ?** Non. Un secret n'est fourni qu'aux services qui le déclarent (`secrets:` au niveau du service), et uniquement aux nœuds qui hébergent leurs tâches. Le déclarer au niveau global de la stack ne suffit pas.
5. **`docker secret inspect` et `docker secret ls`.** `ls` liste les secrets (ID, nom, dates). `inspect` affiche les métadonnées détaillées d'un secret (version, dates, spécification, étiquettes). Aucune des deux ne montre la valeur.
6. **Pourquoi chiffrer.** Les secrets circulent entre les nœuds et sont stockés dans le journal Raft des managers : le chiffrement protège la transmission (TLS mutuel entre les nœuds) et le stockage (chiffrement au repos du Raft), pour qu'une interception réseau ou une copie du disque d'un manager ne révèle pas les valeurs.
7. **Rôle de `external: true`.** Dire que le secret existe déjà dans Swarm et n'est pas créé ni supprimé par la stack. Le fichier Compose ne fait que le référencer, ce qui évite d'y écrire la valeur.
8. **`POSTGRES_PASSWORD` et `POSTGRES_PASSWORD_FILE`.** La première contient le mot de passe lui-même, la seconde contient le **chemin d'un fichier** dont l'image lit le contenu. Avec la seconde, la valeur n'apparaît pas dans la configuration du service ni dans l'environnement du conteneur.
9. **Pourquoi `POSTGRES_PASSWORD_FILE` ne change pas le mot de passe existant.** Ces variables ne servent qu'à l'initialisation d'un répertoire de données vide. Sur un volume déjà initialisé, le script d'entrée ne refait pas l'initialisation, et le mot de passe du rôle est enregistré dans la base elle-même. Pour le changer, il faut le faire dans PostgreSQL (`ALTER ROLE … PASSWORD …`) puis faire pointer le secret vers la nouvelle valeur.
10. **Pourquoi conserver le volume.** C'est lui qui contient la base (les votes) et l'enregistrement du mot de passe. Le supprimer, c'est perdre les données et forcer une réinitialisation qui prendrait alors en compte la nouvelle variable.
11. **Risques des variables d'environnement.** Elles apparaissent dans `docker service inspect` et `docker inspect`, dans l'environnement des processus (`/proc/<pid>/environ`), elles sont héritées par les processus enfants, peuvent finir dans des journaux ou des rapports d'erreur, et sont souvent copiées avec le fichier Compose.
12. **Précautions supplémentaires en entreprise.** Mots de passe robustes, uniques et renouvelés régulièrement ; un secret par service avec le moindre privilège ; ne jamais mettre de secret dans Git (analyse automatique des dépôts, `.gitignore`) ; limiter l'accès à l'API Docker et aux managers (qui permet de lire les secrets) ; activer l'autoverrouillage des managers (`docker swarm update --autolock=true`) pour protéger la clé de chiffrement du Raft ; chiffrer les sauvegardes ; auditer les accès ; envisager un coffre-fort dédié (type HashiCorp Vault) ; et prévoir la rotation, car un secret Swarm est **immuable** : pour le changer, on en crée un nouveau (par exemple `…_v2`) et on met à jour le service.

## Ce que j'en retiens
- Un secret Swarm n'est visible que par les tâches autorisées, sous forme de fichier ; le service ne contient qu'une référence. C'est mieux qu'une variable d'environnement, mais **ce n'est pas une protection contre root sur le nœud** : j'ai pu lire le secret avec un simple `docker exec`.
- Migrer vers les secrets ne change pas le mot de passe réel. Avec un volume déjà initialisé, il faut garder la même valeur (ou changer le mot de passe dans la base).
- Un `stack deploy` réapplique tout le fichier : c'est ce qui a ramené `tp3_vote` à 2 réplicas, conséquence de ma mise à l'échelle du TP5. Il faut garder les fichiers déclaratifs à jour.
- Un redémarrage de la base coupe brièvement les services qui en dépendent.

## Écarts avec le sujet (en toute transparence)
- **Docker** : 29.10.1 sur mes nœuds (le sujet indique 29.9.2).
- **Édition du Compose** : par script (`perl`) plutôt qu'avec `nano`, avec sauvegarde préalable (`compose.yml.avant-tp6`). Le résultat est celui demandé (voir le `diff`).
- **`docker exec -it`** : remplacé par `docker exec` sans terminal interactif, par SSH depuis DOCKER1 (le conteneur de test était sur DOCKER5).
- **Affichage du secret** : au point IV j'ai affiché le contenu (c'est demandé) ; c'est le mot de passe de labo, déjà visible dans le Compose du TP3. Au point VII je ne l'affiche pas. Le script `c-creer-secret.sh` contient la valeur de labo pour créer le fichier, et l'affichage à l'écran la masque.
- **Vote de test** : fait avec `curl` (nouveau votant), pas depuis le navigateur ; j'ai en revanche vérifié les pages de vote et de résultats dans le navigateur.
- **`tp3_vote` à 2 réplicas** après le déploiement (voir plus haut) : je l'ai laissé tel quel, c'est l'état décrit par le Compose.
- **Retour arrière** : décrit, non exécuté.
- Le cluster est laissé avec la stack `tp3` migrée sur le secret `tp6_db_password` (qui doit rester tant que `tp3_db` l'utilise).

## Fichiers
- `compose.avant-tp6.yml` (avant) et `compose.yml` (après), sans mot de passe en clair pour le second.
- `scripts/` (lettre d'ISO en préfixe ; ils référencent `/mnt/...` car l'ISO est monté sur `/mnt`) :
  - `a-audit-compose.sh`, `b-audit-env-et-donnees.sh` : audit
  - `c-creer-secret.sh`, `d-service-test-secret.sh`, `e-nettoyage-et-preparation.sh` : secret et service de test
  - `f-modifier-compose.sh`, `g-verifier-et-deployer.sh`, `h-verifier-secret-et-donnees.sh`, `i-test-applicatif.sh` : migration et vérifications
  - `lib.sh` : fonctions communes
- `captures/` : 14 captures (console de DOCKER1 et navigateur). Le mot de passe de labo apparaît sur les captures d'avant migration (02, 03, 06 : c'est justement ce que l'audit veut montrer) et sur la 05 (point IV, comme demandé par le sujet), mais plus sur celles d'après migration (09 à 14). Aucune capture ne montre de jeton Swarm.
