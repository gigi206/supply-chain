# Étape C : plan et prédictions (écrits avant tout téléchargement)

valkey construit sur l'hôte par la tâche commune, avec l'image de build C `30e1283a`. Ni VM, ni cluster, ni Zot, ni signature. Seul le tirage des sources joint le réseau, sous accord.

## Tirage ([script](../valkey-tirer.sh))

- **Hôte joint** : `github.com` seulement, en anonyme et en https. Deux lectures : la liste des tags de `valkey-io/valkey`, puis le clone d'un seul tag, sans historique. Redirections refusées.
- **Version** : le dernier tag stable `N.N.N`. Le `.spec` de Fedora tiré le 10/12 donne 9.2.2 ; une version plus récente est possible.
- Rien n'est installé, aucun code de valkey n'est exécuté pendant le tirage. Sources gardées dans le cache, jamais dans git.
- **Vérifié** : le commit reçu est celui annoncé, `git fsck`, la version écrite dans les sources. La signature du tag ou du commit est relevée, pas vérifiée : aucune clé de confiance de valkey n'est connue ici.

## Prédictions

| N° | Cas | Attendu | Confiance |
|---|---|---|---|
| C-1 | Dernier tag stable | 9.2.2 ou plus récent, sans `v` | Haute |
| C-2 | Sources | Pas de sous-module ; seul appel au réseau des Makefile : `gtest-parallel`, pour les tests | Haute |
| C-3 | `python3` absent de l'image de build | Construction possible : `commands.def` est livré avec les sources | Moyenne |
| C-4 | Lien dynamique, glibc et bibliothèques nécessaires copiées de l'image de build, image finale vide | Le serveur démarre et répond à `PING` **dans la racine de son image** | Moyenne |
| C-5 | Deux constructions, à des dates différentes | Même image au bit près. Risque connu : `mkreleasehdr.sh` peut inscrire la machine, la date ou l'état git | Faible |
| C-6 | Place dans le tmpfs de 4 Go, recette en une étape, sources montées | Suffit ; environ 2,1 Go plus les fichiers objets | Moyenne |
| C-7 | Syft sur l'image | Aucun paquet nommé valkey : le choix 6 est à poser | Haute |

**Recette** : code jamais modifié, `USE_SYSTEMD=no`, sans TLS ni zstd ; le serveur, le client en ligne de commande et rien d'autre. Lien dynamique plutôt que statique : valkey charge des modules à l'exécution, ce qu'un lien statique avec la glibc ne permet pas proprement.

## Arrêts

- Sous-modules, ou construction qui demande le réseau : arrêt, le propriétaire décide.
- C-5 échoue et ne se règle pas dans la recette : arrêt. Le code ne peut pas être modifié, et le rejeu au bit près est dans le seuil.
- C-6 échoue : arrêt, la taille est figée par la tâche commune.
- **Fin de C** : point d'arrêt prévu, et choix 6 (rendre la version visible au scan).

## Limites connues d'avance

L'hôte n'est ni Kata ni BuildKit v0.34.1 ; la suite de tests de valkey n'est pas jouée ; les bibliothèques embarquées (jemalloc, Lua et autres) ne seront sans doute pas vues par le scan.
