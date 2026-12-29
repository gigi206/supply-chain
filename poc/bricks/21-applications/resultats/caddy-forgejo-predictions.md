# Étape B2 : caddy dans le Forgejo de la plateforme (prédictions)

Écrites le 2026-12-29T17:03:05Z, avant tout accord et tout allumage. Script : [`caddy-forgejo.sh`](../caddy-forgejo.sh), une étape par lancement. Rien n'a été joué contre la VM. L'étape `sec`, sans réseau, charge tout et contrôle les entrées ([journal](caddy-forgejo-sec.log)).

| Étape | Attendu | Confiance |
|---|---|---|
| `allumer` | `sc-stockage` seule ; ssh et Forgejo en moins de 240 s | haute (déjà fait en brique 16, avec `sc-replay`) |
| `miroir` | `mirror/caddy` créé, un run en code 0, tag v2.11.9 = `a356e504` | haute |
| `miroir` | Sortie vers `github.com` ouverte sans le reste du cluster | moyenne : jamais mesuré avec `sc-stockage` sans `sc-confiance` |
| `fork` | `workspace/caddy`, second run en code 0 | haute |
| `controler` | Commit `0d98caea` et arbre `5af03295` égaux à ceux de l'hôte, en lecture anonyme | haute |
| `controler` | Écriture : `poc-sync` oui, `poc-dev` et `poc-amont` non ; aucun webhook ; `sample-app` inchangé | haute |
| `controler` | Journaux de la synchro lisibles à travers Grafana | moyenne |
| `eteindre` | Arrêt propre, réseau arrêté | haute |

**Relevés sans prédiction** : taille du dépôt et durée. Repère : le premier bundle de Traefik pesait 116 Mo.

## Ce que l'allumage déclenche tout seul

- Synchros planifiées de `traefik` (vers `github.com`) et de `sample-app-sync` (interne).
- Mises à jour de Debian de la VM (`apt-daily-upgrade.timer`, vers les dépôts Debian), si leur heure est passée.
- Base Grype du jour, si celle du jour manque (vers `grype.anchore.io`).
- Les agents du cluster cherchent `sc-confiance`, éteinte : erreurs attendues dans les journaux, et des alertes possibles.

## Ce qui change durablement

- Deux dépôts dans Forgejo, et un droit d'écriture de `poc-sync` sur `workspace/caddy`.
- Un fichier de configuration et un dossier d'état dans la VM. **Pas de synchro planifiée** pour caddy.

## Limites

- L'écriture refusée est lue dans les droits rendus par Forgejo, pas essayée par un push.
- La copie prouve que Forgejo a le même commit que l'hôte. Elle ne prouve pas l'auteur : les signatures de l'amont restent non vérifiées.

## Écart avant le passage : les VM sont déjà allumées

Écrit le 2026-12-29T17:16:21Z, avant `miroir`. Accord du propriétaire : « 1 », verbatim, 2026-12-29T17:12:50Z. À la même heure, une autre session allumait les trois VM du cluster pour sa propre opération (OpenBao, Zot, scans). Elle a confirmé que les deux opérations ne se touchent pas et qu'elle éteindra les VM.

- `allumer` et `eteindre` ne sont donc pas joués.
- La sortie vers `github.com` avec `sc-stockage` seule ne sera pas mesurée.
- Les écritures de l'autre session n'entrent pas dans ces relevés.

## Contrôle, passage 2

Écrit le 2026-12-29T17:17:24Z. Au passage 1, un KO : l'API de Forgejo 15.0.11 rend l'identifiant du commit à la place de celui de l'arbre. Défaut de mon contrôle, qui lisait un résumé et non les objets. Corrigé : l'arbre est lu dans les objets git reçus par une lecture anonyme. Attendu : tout OK.
