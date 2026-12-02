# TP2 – Docker Swarm : déployer, administrer et tester la résilience

Anouer OUERGHI – M2 IW

## Ce qu'il fallait faire
Sur le cluster du TP1 (DOCKER1 manager, DOCKER2 et DOCKER3 workers), déployer un service nginx, regarder comment Swarm le place sur les nœuds, changer le nombre de réplicas, puis éteindre une VM pour voir si le service survit. À la fin, on redémarre la VM, on vérifie que le nœud revient, et on nettoie.

Tout est fait sur mes 3 VM VirtualBox, depuis DOCKER1. Les commandes sont dans `scripts/` (je les ai mises dans un petit ISO monté sur DOCKER1, pour ne pas les retaper à la main dans la console de la VM).

## Déroulé

### A. Déployer le service
```bash
docker service create --name web-test --replicas 2 --publish published=8080,target=80 nginx:alpine
docker service ls
docker service ps web-test
```
Le service est `replicated`, 2/2, et Swarm a mis une tâche sur DOCKER1 et une sur DOCKER3.

![Déploiement](captures/01-deploiement-web-test.jpg)

### B. Inspecter et tester
```bash
docker service inspect --format '{{json .Spec.Mode}}' web-test
docker service inspect --format '{{json .Endpoint.Spec.Ports}}' web-test
curl -I http://192.168.100.3:8080
```
- Mode : `{"Replicated":{"Replicas":2}}`
- Port : `PublishedPort 8080 → TargetPort 80`, `PublishMode: ingress` (c'est le routing mesh)
- `curl -I` : `HTTP/1.1 200 OK`, `Server: nginx/1.31.10`

Je n'ai pas ouvert la page nginx dans un navigateur : mon cluster est derrière un NAT Network sans redirection de port vers Windows, donc j'ai testé avec `curl` depuis DOCKER1.

![inspect et curl](captures/02-inspect-et-curl.jpg)

### C. Changer le nombre de réplicas
`docker service scale web-test=3` : 3/3, une tâche par nœud (DOCKER1, DOCKER2, DOCKER3). Swarm répartit seul les tâches.

![scale 3](captures/03-scale-3-replicas.jpg)

Puis `docker service scale web-test=1` : il ne reste qu'une tâche. Swarm a gardé celle de **DOCKER1**, donc sur le manager.

![scale 1](captures/04-scale-1-replica.jpg)

**Petit écart par rapport au sujet.** Le TP s'attend à ce que la dernière tâche soit sur un worker, qu'on éteint ensuite. Moi elle était sur le manager, et si j'éteins le manager de mon cluster à un seul manager, je perds le quorum Raft et je ne peux plus rien commander. J'ai donc mis DOCKER1 en `drain` pour forcer le déplacement :
```bash
docker node update --availability drain DOCKER1
```
La tâche est repartie sur **DOCKER2** (l'ancienne passe en `Shutdown`). Ensuite j'ai remis DOCKER1 en `active` (`docker node update --availability active DOCKER1`) ; on le revoit `Active` sur la dernière capture de `docker node ls`.

![drain](captures/05-drain-docker1-tache-sur-docker2.jpg)

### D. Éteindre le worker qui héberge la tâche
J'ai éteint **DOCKER2** depuis VirtualBox (Machine > Stop > Shut Down, qui envoie un arrêt ACPI : même effet qu'un `poweroff` dans la VM).

![DOCKER2 éteinte](captures/06-docker2-eteinte-virtualbox.jpg)

Observation sur DOCKER1 après quelques dizaines de secondes :
- `docker node ls` : DOCKER2 est `Down`, DOCKER1 et DOCKER3 `Ready/Active`
- `docker service ps web-test` : une nouvelle tâche `web-test.1` tourne sur **DOCKER3**, et l'ancienne (DOCKER2) est en `Shutdown` côté état désiré
- le service reste disponible, avec une tâche qui tourne

Détail que j'ai remarqué : juste après la panne, `docker service ls` affichait `2/1` au lieu de `1/1`. Swarm ne peut pas confirmer l'état de l'ancienne tâche tant que DOCKER2 ne répond pas, elle apparaît encore « Running » côté état courant. Ça se corrige quand le nœud revient.

![DOCKER2 Down, tâche replanifiée](captures/07-docker2-down-tache-replanifiee.jpg)

### E. Redémarrer DOCKER2 et vérifier
Je l'ai redémarrée depuis VirtualBox (elle arrive sur l'invite de login) puis, sur DOCKER1 :
```bash
docker node ls
docker service ps web-test
docker service ls
```
DOCKER2 est de nouveau `Ready` et `Active`, l'ancienne tâche est bien `Shutdown`, la nouvelle reste sur DOCKER3 et le service est à **1/1**. Le service n'a pas été rééquilibré vers DOCKER2 : Swarm ne déplace pas une tâche qui tourne bien, juste parce qu'un nœud est revenu.

![Retour de DOCKER2](captures/08-docker2-retour-ready-active.jpg)

### F. Nettoyage
```bash
docker service rm web-test
docker service ls
```
La liste est vide (juste l'en-tête).

![Nettoyage](captures/09-nettoyage.jpg)

## Réponses aux questions

**1. Différence entre un manager et un worker ?**
Le manager (DOCKER1) garde l'état du cluster, prend les décisions (ordonnancement, réconciliation) et reçoit les commandes `docker service ...` ; les managers se synchronisent avec Raft. Les workers (DOCKER2, DOCKER3) exécutent les conteneurs qu'on leur envoie. Dans mon cluster il n'y a qu'un manager, donc s'il tombe je ne peux plus administrer le cluster.

**2. Service `replicated` et nombre de réplicas ?**
En mode `replicated`, on indique un nombre voulu de copies (tâches) du service et Swarm les répartit sur les nœuds disponibles. Le nombre de réplicas, c'est l'état désiré ; Swarm compare en permanence avec ce qui tourne et corrige s'il y a un écart. (Le mode `global`, lui, met une tâche par nœud.)

**3. Pourquoi le port 8080 répond via le manager alors que la tâche est sur DOCKER2 ?**
À cause du routing mesh (réseau `ingress`) : un port publié est ouvert sur tous les nœuds du cluster, même ceux qui n'hébergent pas de tâche. Le nœud qui reçoit la requête la renvoie vers une tâche qui tourne, où qu'elle soit. Dans mon test, j'ai fait le `curl` sur l'IP de DOCKER1 et j'ai eu le 200 OK.

**4. Que fait le manager quand un nœud qui héberge une tâche devient indisponible ?**
Il détecte que le nœud est `Down` (plus de heartbeat), considère les tâches de ce nœud comme perdues et en crée de nouvelles sur les nœuds disponibles pour revenir à l'état désiré. C'est ce que j'ai vu : nouvelle tâche sur DOCKER3 quand DOCKER2 s'est éteinte.

**5. Arrêt d'une VM vs réduction volontaire des réplicas ?**
Avec `scale`, c'est moi qui change l'état désiré (3 → 1) : Swarm arrête proprement les tâches en trop et ne recrée rien. Quand je coupe la VM, l'état désiré ne change pas (toujours 1 réplica) : c'est un incident, donc Swarm replanifie la tâche ailleurs pour conserver 1 réplica.

**6. Pourquoi le jeton de jonction doit rester secret ?**
Celui qui connaît le jeton et peut joindre le port 2377 du manager peut ajouter un nœud au cluster. Avec le jeton manager, il pourrait même devenir manager. Un nœud ajouté de force peut recevoir des tâches et des secrets. Si le jeton fuite, on le change avec `docker swarm join-token --rotate worker`. C'est pour ça qu'il n'apparaît nulle part dans ce dépôt.

**7. Quels contrôles confirment que DOCKER2 est revenu ?**
`docker node ls` : DOCKER2 en `Ready` et `Active`. Puis `docker service ps web-test` pour voir l'historique des tâches et que le service est bien à 1/1 avec `docker service ls`. On peut aussi vérifier que la VM répond (ping 192.168.100.4) et que `docker info` sur DOCKER2 indique `Swarm: active`.

**8. Que doit afficher `docker service ls` après le nettoyage ?**
Seulement la ligne d'en-tête (`ID NAME MODE REPLICAS IMAGE PORTS`), sans aucun service.

## Ce que j'ai retenu
- Swarm ne vise pas « une tâche par nœud » mais un **état désiré**, et se corrige tout seul.
- Le placement n'est pas à moi : après le `scale` à 1, la tâche restante était sur le manager, et j'ai dû utiliser `drain` pour la déplacer.
- Avec un seul manager, éteindre le manager serait catastrophique (pas de quorum). En vrai on met 3 managers.
- Un nœud qui revient ne récupère pas automatiquement des tâches.

## Difficultés
- Mes VM n'ont pas de copier-coller depuis Windows, donc j'ai regroupé les commandes en scripts (`scripts/`) montés via un ISO.
- Le disque ISO était verrouillé par la VM au moment de le changer ; j'ai dû forcer l'éjection dans VirtualBox.
