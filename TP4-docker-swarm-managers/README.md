# TP4 – Ajout de managers (quorum et test de panne)

Anouer OUERGHI – M2 IW

## Ce qu'il fallait faire
Passer mon cluster de 1 manager + 2 workers à **3 managers + 2 workers** : créer deux nouvelles VM (DOCKER4 en 192.168.100.6 et DOCKER5 en 192.168.100.7) à partir de DOCKER1, y installer Docker, les joindre au Swarm **comme managers**, puis comprendre le quorum Raft en coupant Docker sur DOCKER4 (un seul manager, jamais DOCKER1) et en le remettant en route.

Cible du sujet : 5 nœuds `Ready/Active`, 3 managers, DOCKER1 `Leader`, DOCKER4 et DOCKER5 `Reachable`.

Dans la console des VM je n'ai pas de copier-coller : comme pour les TP précédents, les commandes sont regroupées dans des scripts que je monte dans la VM avec un ISO. Sur l'ISO ils portent des noms d'une lettre (plus simple à taper), je garde cette lettre en préfixe dans `scripts/`.

## Déroulé

### I. État initial
Avant de toucher à quoi que ce soit, `docker node ls` sur DOCKER1 : 3 nœuds `Ready/Active`, DOCKER1 `Leader`, DOCKER2 et DOCKER3 workers (colonne manager vide). Mes trois VM ont déjà leur instantané `avant-installation` du TP1, je n'en ai pas pris d'autre.

![État initial](captures/00-etat-initial-docker1-node-ls.jpg)

### II. Créer DOCKER4 et DOCKER5
Avec VirtualBox : *Cloner* sur DOCKER1, **clone intégral** (pas lié, donc indépendant), avec « Générer de nouvelles adresses MAC ». Je l'ai fait en partant de l'instantané `avant-installation` (la VM propre d'avant Docker et Swarm) et non de l'état actuel de DOCKER1, sinon j'aurais copié le nœud Swarm de DOCKER1 avec son identité. Je n'ai pas restauré l'instantané sur DOCKER1 : il continue de tourner.

Les clones sont encore des copies de DOCKER1 (même nom, même IP .3). Pour éviter un conflit d'IP avec le vrai DOCKER1, j'ai **décoché « câble branché »** sur la carte réseau de chaque clone avant le premier démarrage, je les ai personnalisés hors réseau, puis rebranché le câble.

Personnalisation (script `a` pour DOCKER4, `b` pour DOCKER5, fonction `perso` dans `lib.sh`) : nom d'hôte, **nouveau `machine-id`** (`rm /etc/machine-id` puis `systemd-machine-id-setup`), nouvelles clés SSH, IP statique .6 ou .7, passerelle 192.168.100.1, DNS, `/etc/hosts` avec DOCKER1 à DOCKER5.

![DOCKER4 personnalisé](captures/01-docker4-personnalisation.jpg)
![DOCKER5 personnalisé](captures/04-docker5-personnalisation.jpg)

Les deux `machine-id` générés sont différents (`c3076bcb…` pour DOCKER4, `48140cd6…` pour DOCKER5). C'est ce que demandait le sujet : deux machines avec le même identifiant, ça pose des problèmes (systemd, DHCP, etc.).

Une remarque sur les captures : le prompt affiche encore `root@DOCKER1` parce que j'avais ouvert ma session avant de changer le nom d'hôte. `hostnamectl --static` et le titre de la fenêtre montrent bien DOCKER4 ou DOCKER5.

### III. Installer Docker sur les clones
J'ai réutilisé le script d'installation du TP1 (dépôt officiel Docker, script `c`). Sur les deux clones : Docker Engine **29.10.1**, Compose v5.8.1, Buildx v0.39.1, `hello-world` OK. Le sujet cite la 29.9.2 : c'est juste la version qui était la plus récente chez moi, et c'est la même que sur DOCKER1 à DOCKER3, ce qui est le plus important.

Sur DOCKER4 le script s'est arrêté après `docker info | head -20` : avec `set -o pipefail`, `head` ferme le tube et le script sort en erreur. Docker était bien installé, j'ai donc lancé le reste à la main (`hello-world`, `docker compose version`, `docker buildx version`, `systemctl is-active docker`). Sur DOCKER5 le script est allé jusqu'au bout.

![DOCKER4 docker info](captures/02a-docker4-docker-info.jpg)
![DOCKER4 hello-world](captures/02-docker4-hello-world.jpg)
![DOCKER5 hello-world](captures/05-docker5-docker-hello-world.jpg)

Swarm doit être **inactif** avant la jonction, et je n'ai surtout pas fait `docker swarm init` : `docker node ls` répond « This node is not a swarm manager » et `docker info` donne `Swarm: inactive`.

![Swarm inactif sur DOCKER4](captures/03-docker4-compose-buildx-swarm-inactif.jpg)

**Connectivité avant la jonction** (script `d`, lancé sur chaque clone) : ping de .3, .4, .5, .6, .7, ports TCP **2377** et **7946** de DOCKER1, résolution DNS, heure, `Swarm: inactive`. Tout est bon : ping OK partout, ports ouverts. (Rappel des ports Swarm : 2377/tcp gestion du cluster, 7946 tcp+udp communication entre nœuds, 4789/udp réseau overlay. Je n'ai rien ouvert vers l'extérieur, c'est du réseau privé NAT.)

![DOCKER4 connectivité](captures/07-docker4-connectivite-av-jonction.jpg)
![DOCKER5 connectivité](captures/06-docker5-connectivite-av-jonction.jpg)

Au passage, on voit sur ces deux captures que l'heure des clones n'est pas la même (11:02 et 10:56) : j'y reviens plus bas, ça m'a posé problème.

### IV. Joindre DOCKER4 et DOCKER5 comme managers
Le jeton manager est un secret : s'il fuite, n'importe qui peut devenir manager. Je ne voulais ni le voir à l'écran, ni l'avoir dans une capture, ni dans ce dépôt. Comme DOCKER1 n'a pas de serveur SSH, j'ai fait ceci :

- sur DOCKER1, le script `t` lit le jeton avec `docker swarm join-token manager -q` dans une variable (jamais affichée) et l'envoie **une seule fois** à 192.168.100.6 et une seule fois à 192.168.100.7, puis s'arrête (3 minutes maximum) ;
- sur chaque clone, le script `e` récupère le jeton dans une variable et lance `docker swarm join --token "$T" 192.168.100.3:2377`. À l'écran il n'y a que `--token <JETON_MANAGER>`.

Ce n'est pas du chiffré (le jeton circule en clair quelques secondes sur le réseau privé du labo, vers deux IP précises), mais c'est un compromis acceptable ici, et surtout il n'apparaît nulle part. En vrai je lirais la commande sur DOCKER1 avec `docker swarm join-token manager` et je la taperais sur le clone.

DOCKER5 : `This node joined a swarm as a manager.` Le résumé de `docker info` : `Swarm: active | manager: true | noeuds: 5 | managers: 2`.

![DOCKER5 rejoint](captures/08-docker5-join-manager.jpg)

DOCKER4 : `This node joined a swarm as a manager.`, `managers: 3`.

![DOCKER4 rejoint](captures/10-docker4-join-manager.jpg)

**Ce qui s'est mal passé (et que je documente parce que c'est instructif).** Ma première tentative sur DOCKER4 a échoué avec `certificate ... not valid before ... x509: certificate has expired or is not yet valid`. La cause : les clones ont repris l'état mémoire enregistré de l'instantané, et leur horloge était en retard de plusieurs heures par rapport à DOCKER1. Un certificat Swarm tout juste émis est « pas encore valide » pour une machine qui croit être dans le passé. J'ai remis les horloges à l'heure avec `date -s` : l'horloge s'est ensuite recalée toute seule sur l'heure réelle de la machine hôte, et la jonction a alors marché.
Mais cette tentative ratée a laissé dans le cluster un **nœud fantôme** : une ligne `Unknown`, sans nom d'hôte, sans statut manager. DOCKER4 n'avait pas vraiment rejoint, mais Swarm avait déjà créé l'entrée.

![Nœud fantôme](captures/09-noeud-fantome-apres-join-rate.jpg)

Je l'ai supprimé avec `docker node rm --force <id>` depuis DOCKER1 avant de refaire la jonction de DOCKER4, sinon j'aurais eu 6 nœuds au lieu de 5. Retenu : quand un `join` échoue, toujours refaire un `docker node ls` pour vérifier qu'il n'a pas laissé de résidu.

**Résultat côté DOCKER1** : 5 nœuds, tous `Ready/Active`, DOCKER1 `Leader`, DOCKER4 et DOCKER5 `Reachable`, DOCKER2 et DOCKER3 sans rôle manager. C'est le critère final du sujet.

![5 nœuds](captures/11-docker1-node-ls-5-noeuds.jpg)

### V. Quorum et test de panne

#### A. Le quorum Raft
Les managers se mettent d'accord sur l'état du cluster avec l'algorithme Raft. Pour qu'une décision soit prise, il faut la **majorité absolue** des managers configurés :

`Quorum = ⌊N / 2⌋ + 1`  (N = nombre de managers)

| Managers configurés | Disponibles | Quorum atteint ? | Effet |
|---|---|---|---|
| 3 | 3 | Oui | Fonctionnement normal |
| 3 | 2 | Oui | Le cluster reste administrable |
| 3 | 1 | **Non** | Gestion Raft indisponible |

Avec N = 3, le quorum est ⌊3/2⌋ + 1 = 2 : on tolère la perte d'**un** manager. Si on en perd deux, plus aucune opération de gestion (création, modification, mise à l'échelle de services) n'est possible tant que le quorum n'est pas rétabli. Les conteneurs déjà lancés continuent de tourner, mais Swarm ne peut plus les « réconcilier » (par exemple en relancer un qui plante). Pour mémoire, avec 5 managers le quorum est 3 et on tolère 2 pannes ; c'est pourquoi on prend un nombre impair de managers (4 managers ne tolèrent qu'une panne, comme 3). Je n'ai testé que le cas à 1 panne, le sujet interdit d'arrêter deux managers : le cas « quorum perdu » reste de la théorie pour moi.

#### B. Avant l'incident
Pour avoir quelque chose à observer, j'ai déployé une petite stack de test `tp4` (script `g`, fichier [`stack-test.yml`](stack-test.yml)) :
- `tp4_web` : nginx, **4 réplicas**, sans contrainte (Swarm répartit comme il veut) ;
- `tp4_cache` : redis, 1 réplica, **contrainte `node.hostname == DOCKER1`**, qui joue le rôle du service lié à un nœud précis (comme la base du TP3 liée à DOCKER1 par son volume local).

J'ai pris cette stack plutôt que celle du TP3 parce qu'elle est beaucoup plus légère (5 VM sur mon PC, la mémoire est comptée).

![Déploiement](captures/12-deploiement-stack-test.jpg)

État relevé avant l'incident (script `h` = `docker node ls`, `docker service ls`, `docker service ps` des deux services, extrait de `docker info`) : 5 nœuds `Ready`, 3 managers, `tp4_web` 4/4 réparti sur DOCKER4, DOCKER5, DOCKER1 et DOCKER3, `tp4_cache` 1/1 sur DOCKER1, `Swarm: active`, `Managers: 3`, `Nodes: 5`.

![Avant incident](captures/13-avant-incident-etat-complet.jpg)

#### C. L'incident : `systemctl stop docker` sur DOCKER4 uniquement
```bash
# Sur DOCKER4 uniquement
systemctl stop docker
systemctl is-active docker     # inactive
```
Le message d'avertissement vient de `docker.socket`, qui peut relancer Docker si quelque chose lui parle : je n'ai donc rien lancé avec `docker` sur DOCKER4 pendant le test. Je n'ai touché ni à DOCKER1, ni à un deuxième manager.

![Arrêt de Docker sur DOCKER4](captures/14-docker4-systemctl-stop-docker.jpg)

Observations depuis DOCKER1, environ une minute plus tard :

- **DOCKER4** : `STATUS Down` et `MANAGER STATUS Unreachable`. Swarm l'a détecté grâce au heartbeat (5 s).
- **DOCKER1 (Leader) et DOCKER5 (Reachable)** : 2 managers sur 3, le quorum est donc maintenu. La preuve concrète : mes commandes `docker node ls`, `docker service ls`, `docker service ps` répondent normalement, ce qui n'arriverait pas sans quorum. `docker info` affiche toujours `Managers: 3` et `Nodes: 5` : c'est le nombre de managers *configurés*, pas disponibles.
- **`tp4_web` (aucune contrainte)** : la tâche qui était sur DOCKER4 est marquée `Shutdown`, et Swarm en a recréé une immédiatement sur DOCKER2 (`Running`). Le service est resté à 4 réplicas actifs. Un instant, `docker service ls` a affiché `5/4` : la tâche de DOCKER4 était encore comptée `Running` le temps que Swarm constate la panne, alors que la nouvelle était déjà lancée. Ça se corrige tout seul.
- **`tp4_cache` (contrainte DOCKER1)** : n'était pas sur DOCKER4, donc aucun effet, `Running` sur DOCKER1. Sa contrainte de placement/stockage le lie à DOCKER1, qu'il ne fallait pas arrêter. Si DOCKER1 était tombé, ce service n'aurait pas pu être replanifié ailleurs à cause de la contrainte (et son volume local serait resté sur DOCKER1), alors qu'un service sans contrainte comme `tp4_web` se replanifie partout. C'est la raison de la consigne « ne pas arrêter DOCKER1 ».

![Pendant l'incident](captures/15-pendant-incident-docker4-down.jpg)

#### D. Rétablissement
```bash
# Sur DOCKER4
systemctl start docker
systemctl is-active docker     # active
```
![Docker redémarré sur DOCKER4](captures/16-docker4-systemctl-start-docker.jpg)

Depuis DOCKER1, après quelques secondes : DOCKER4 est de nouveau `Ready/Active` et `Reachable`, 5 nœuds, 3 managers, DOCKER1 est resté `Leader` pendant tout le test (je ne l'ai jamais touché). `tp4_web` est à 4/4. La tâche recréée sur DOCKER2 y est restée : **Swarm ne rééquilibre pas tout seul** quand un nœud revient, l'ancienne tâche de DOCKER4 reste simplement en `Shutdown` dans l'historique.

![Après restauration](captures/17-apres-restauration-etat-complet.jpg)

Pour finir, j'ai supprimé la stack de test (script `i`) et vérifié le résultat final : 5 nœuds, DOCKER1 `Leader`, DOCKER4 et DOCKER5 `Reachable`, plus aucun service. Les VM DOCKER4 et DOCKER5 restent allumées et dans le cluster.

![État final](captures/18-etat-final-node-ls.jpg)

### Retour arrière (non exécuté)
Si je devais retirer un clone du cluster, la procédure du sujet est : depuis un manager, `docker node demote DOCKER4` (le nœud redevient simple worker, le quorum est recalculé), puis `docker node rm DOCKER4`, et sur DOCKER4 lui-même `docker swarm leave`. L'ordre compte : on rétrograde avant de supprimer pour ne pas laisser les managers avec un membre Raft fantôme. Et jamais de `demote` ni de `rm` sur DOCKER1. Je ne l'ai pas exécuté, puisque je garde DOCKER4 et DOCKER5 dans mon cluster.

## Ce que j'en retiens
- Un cluster à 3 managers survit à la perte d'un manager (quorum = 2), à 2 pertes il se bloque : il faut donc un nombre **impair** de managers, répartis idéalement sur des machines différentes.
- Un manager qui tombe n'arrête pas les applications : les services sans contrainte sont replanifiés sur les autres nœuds en quelques secondes.
- Les services liés à un nœud (contrainte de placement, volume local) ne bénéficient pas de cette souplesse.
- Le cloner une VM demande des précautions : nouvelle adresse MAC, nouveau `machine-id`, nouveau nom d'hôte, nouvelle IP, et **ne jamais cloner une VM qui est déjà dans un Swarm** (ils auraient la même identité de nœud). L'horloge compte aussi : Swarm utilise des certificats.
- Le jeton manager est un secret à protéger autant qu'un mot de passe.

## Écarts avec le sujet (en toute transparence)
- Instantané de départ : `avant-installation` (c'est le nom que j'avais donné au TP1), à la place de `pre-docker-swarm` cité dans le sujet.
- Les clones sont repartis de l'état enregistré de l'instantané (VM « sauvegardée »), ce qui explique leur horloge en retard. Je ne les ai pas laissés éteints à la fin de l'étape II : je les ai démarrés l'un après l'autre pour les personnaliser.
- Docker 29.10.1 au lieu de 29.9.2.
- Stack de test légère (nginx + redis) à la place d'un service du TP3.
- Jonction par un petit script qui transmet le jeton sans l'afficher (voir IV), à la place de la commande tapée à la main.
- Je n'ai pas testé la perte de quorum (deux managers arrêtés) ni exécuté le retour arrière : le sujet le déconseille ou ne le demande pas à exécuter.

## Fichiers
- [`stack-test.yml`](stack-test.yml) : la stack de test.
- [`scripts/`](scripts) : `lib.sh` (fonctions communes, dont la personnalisation des clones), puis `a` à `i` dans l'ordre de ce compte rendu. Aucun secret dedans : le jeton n'est jamais écrit dans un fichier.
- [`captures/`](captures) : captures numérotées dans l'ordre du déroulé.
