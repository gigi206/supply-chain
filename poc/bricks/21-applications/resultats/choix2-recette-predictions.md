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

## Résultats (2026-12-30T22:42:51Z, [journal](choix2-recette.log))

**R2-1 à R2-5 tenues**, 11 contrôles conformes, 0 écart.

- La construction réussit en 15 s et livre une image qui contient une archive de compilation nommée `sample-app`. Elle ne s'exécute pas.
- **Les règles de la porte ne refusent rien**, que les deux tâches soient celles de `sample-app` ou la seule construction.

**Relecture après ce passage** (le conseiller, une fois les résultats enregistrés) : la portée était trop large et une mesure manquait au journal. Les paragraphes suivants remplacent ceux de `ba51c5f0`.

**Écarts de ce passage** : banc lancé avant d'être relu ; aucun cas ne devait refuser, donc rien ne montrait que le banc sait refuser ; Syft joué hors journal ; état de BuildKit (`bk`, 1,5 Go) effacé sans l'annoncer, alors que le script disait le travail gardé.

## Second passage : prédictions (écrites le 2026-12-30T22:45:59Z, avant)

| Prédiction | Attendu |
|---|---|
| R2-1 à R2-5 | Comme au premier passage, même image `4c560b41` |
| R2-6 | Syft ne voit aucun composant versionné dans l'image (0, déjà vu hors journal) |
| Témoin | Une construction d'empreinte non inscrite est refusée : `trusted_task.trusted` |

### Résultats (2026-12-30T22:46:20Z, [journal](choix2-recette-passage2.log))

Toutes tenues, 14 contrôles conformes, 0 écart. Même image `4c560b41`.

## Ce que cela montre

- **Neuf** : la recette de `sample-app`, appliquée à la source de caddy, réussit sans erreur et livre une image inutilisable.
- **Déjà connu, confirmé** : les règles de la porte admettent toute construction inscrite, sans regarder à quelle application elle est destinée ([banc du 29/12](choix2-porte.log), cas V2).

**Autres barrières** (lues dans le code, sauf mention) :

- **Scan** : Syft ne voit rien dans cette image (mesuré), et `scanner.sh` (07a, ligne 92) s'arrête sans composant versionné, donc avant de signer. C'est un effet du contenu, pas un contrôle de la recette : une mauvaise recette qui donnerait un vrai programme passerait ce filtre-là.
- **Rejeu** : il prend la recette dans la tâche signée que cite la provenance, pas dans la déclaration (`rejeu-caddy/verifier_image.py`, ligne 134). Les outils de caddy refuseraient sans doute cette tâche-ci, parce qu'ils exigent l'option `VERSION` (ligne 152) ; c'est un effet de leur spécialisation. `vsa.py` décide sur l'image reconstruite, le lien coupé, la version, les heures et les signatures ; il ne compare pas la recette à celle de l'application.

## Ce que cela ne montre pas

- **Rien n'a été construit dans la plateforme.** La vérification 2 du choix 2 était écrite pour elle : le propriétaire a accepté cette mesure à la place (« 1 », verbatim, 2026-12-30T22:47:29Z, sur la question « Est-ce que l'essai fait sur l'hôte suffit pour passer au bilan (1), ou veux-tu l'essai dans la plateforme (2) ? »).
- **La provenance jugée est artificielle** : celle de `c2-caddy-1`, où seules les empreintes de tâches changent. Aucune des deux pipelines signées ne la produirait. Celle de caddy fixe ses tâches par empreinte. Celle de `sample-app` accepte un autre dépôt en paramètre, mais elle fixe sa propre fermeture, son `web/dist` et le nom d'image publié. Il faudrait donc une pipeline signée de plus : la politique d'admission refuse une définition en ligne et n'accepte que les pipelines de `tekton/pipelines`, dont la signature est exigée (`08-trust-plane/politique/admission.yaml` et `verification-policy.yaml`, relus, non réessayés ici). Le cas « pipeline de `sample-app` lancée sur le dépôt de caddy » n'a pas été essayé.
- **Tâche jouée** : la recette de `4dcbc4b7` (Go 1.26.11), pas celle que l'autre session met en service en Go 1.26.12.
