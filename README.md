# Docker Swarm : mes TP

**Anouer OUERGHI** – M2 IW
Cours : *Clusteurisation de conteneurs* (Docker Swarm)

Ici je dépose mes TP du cours, un dossier par TP, avec mon compte rendu, les scripts que j'ai utilisés et des captures d'écran.

| TP | Sujet | État |
|----|-------|------|
| [TP1](TP1-docker-swarm/README.md) | Installer et valider un cluster Swarm sur 3 VM Debian 12 | Fait et validé |
| [TP2](TP2-docker-swarm-resilience/README.md) | Déployer un service, le faire évoluer et tester la résilience (panne d'un worker) | Fait et validé |
| [TP3](TP3-docker-stack-vote/README.md) | Déployer une application multi-tiers (vote) avec Docker Stack, mise à l'échelle | Fait et validé |
| [TP4](TP4-docker-swarm-managers/README.md) | Ajouter deux managers (3 managers au total), comprendre le quorum Raft, test de panne d'un manager | Fait et validé |
| [TP5](TP5-docker-swarm-rolling-update/README.md) | Mettre à jour un service : build d'une image personnalisée, distribution, rolling update, rollback | Fait et validé |
| [TP6](TP6-docker-swarm-secrets/README.md) | Gérer les secrets : créer un secret Swarm, migrer PostgreSQL sans perdre les données | Fait et validé |

Le dossier `notes-cours/` contient mes notes de révision du cours.

Une règle que je me suis fixée : aucun secret dans le dépôt (jeton de jointure Swarm, mots de passe). Sur les captures, le jeton est masqué ou la zone est recadrée.
