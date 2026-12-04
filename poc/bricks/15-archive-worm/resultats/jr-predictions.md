# Brique 15, relevé Rook : prédictions (écrites avant la question)

Écrites le 04/12/2026, après les deux messages du propriétaire sur Rook (16:19:15Z) et sur une seule VM (16:21:16Z), avant toute question et avant le script. Le relevé n'est pas accordé. Le script (`jr-releve.sh`, script frère) sera écrit après l'accord et commité avant le passage.

## Ce que le relevé ferait, s'il est accordé

Une lecture à distance, en lecture seule, vers **un seul hôte** : `api.github.com` (`gh` sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire). Dépôt `rook/rook`, à sa dernière release. Pages et exemples trouvés par leur chemin dans l'arbre à l'étiquette ; chaque fichier gardé sous son nom dans `~/.cache/supply-chain-poc/15/jr` (hors git) ; toutes les lignes des motifs clés imprimées. Rien n'est installé, rien n'est lu dans le cluster.

1. Santé : release, commits, comptes de fusion (comptés), SECURITY.md, avis ; signatures des images ou des releases décrites.
2. Prérequis : disques des OSD (périphérique brut, partition, volume persistant), noyau, modules.
3. Privilèges : pods privilégiés, `hostNetwork`, `hostPath`, niveau Pod Security demandé pour l'espace de Rook.
4. Exemple d'un seul nœud (fichier d'exemple de test) et exemple d'object store.
5. Object Lock : champ de la ressource d'object store, ou rien (verrou par l'API S3).
6. Versions de Ceph prises en charge (21.2 comprise ou non).

## Prédictions

| N° | Prédiction | Confiance | Item |
|---|---|---|---|
| V1 | Rook a publié une release dans le dernier mois (v1.21.3 du 24/11 au relevé B9) | haute | 1 |
| V2 | Les exemples de Rook comprennent un cluster de test d'un seul nœud | haute | 4 |
| V3 | Les OSD demandent un périphérique brut, une partition ou un volume persistant en mode bloc ; pas de dossier | moyenne | 2 |
| V4 | L'opérateur ou les OSD tournent en pods privilégiés, ou avec `hostPath` ou `hostNetwork` ; la documentation demande le niveau Pod Security `privileged` pour l'espace de Rook | moyenne | 3 |
| V5 | La ressource d'object store n'a aucun champ Object Lock : le verrou se pose par l'API S3 (comme le relevé B9) | moyenne | 5 |
| V6 | Rook prend en charge Ceph 21.2 (Umbrella) | moyenne | 6 |
| V7 | Les images de Rook sont signées (cosign ou autre), d'après sa documentation ou ses releases | basse | 1 |

**V3 et V4 comptent le plus** : un pod privilégié ou un disque brut demandent des exemptions dans le cluster durci (`cis`) et un disque ajouté à une VM, chacun sous son propre accord. V2 dit si un seul nœud est prévu par Rook lui-même.

## Ce que le relevé ne mesure pas

- L'état du cluster (Rook présent ou non) : non relu.
- Le gain de mémoire ou de disque d'une seule VM : non chiffré.
- Aucun comportement face à COMPLIANCE.
