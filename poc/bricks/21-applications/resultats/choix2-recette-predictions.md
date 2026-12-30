# Choix 2, vérification 2 : la source de caddy avec la recette de `sample-app`

Écrit le 2026-12-30T22:42:27Z, avant le passage. Banc : [`choix2-recette.sh`](../choix2-recette.sh), hôte seul.

**Question** : la porte voit-elle qu'une application a été construite avec la recette d'une autre ? La liste revue dit déjà que non, dans son commentaire. Ici, on le mesure sur les règles, et on regarde ce que donnerait l'image.

| Prédiction | Attendu | Confiance |
|---|---|---|
| R2-1 | La construction réussit : la racine du dépôt de caddy est une bibliothèque, que `go build -o` compile sans erreur | moyenne |
| R2-2 | Le fichier livré est une archive de compilation (`!<arch>`), pas un programme | moyenne |
| R2-3 | Il ne s'exécute pas | haute si R2-2 |
| R2-4 | Règles de la porte : **aucun refus** avec les deux tâches de `sample-app` | haute |
| R2-5 | De même si seule la tâche de construction est remplacée | haute |

**Si R2-4 se confirme**, c'est la réserve prévue au bilan : la porte garantit la source et des tâches revues, pas que la recette soit celle de l'application.

**Ce que ce banc ne mesure pas** : la plateforme elle-même. La provenance de R2-4 et R2-5 est fabriquée à partir de la vraie, jamais signée. Une construction dans le cluster demanderait des écritures dans Zot, de la place sur `sc-build` et un accord. En service, l'image serait aussi arrêtée tant qu'elle n'a ni attestation de rejeu ni scan.
