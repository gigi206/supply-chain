# Étape B : résultats

Hôte seul, sans réseau, le 31/12/2026. Plan et prédictions : [b-predictions.md](b-predictions.md). Rien n'est appliqué ni signé : `porte.rego`, `applications.py` et `applications/caddy.json`, en vigueur, sont inchangés.

## Réponse au point d'arrêt

**La règle lie la recette à l'application**, sur des provenances réelles ou modifiées. Aujourd'hui, la porte admet la source de caddy construite par une autre tâche approuvée (réserve 1 de la 21) ; avec la règle, elle la refuse. **La tâche commune redonne caddy au bit près.** R-5, R-7 et T-1 tiennent : le choix 2 n'a pas à être reposé.

| N° | Verdict | Preuve |
|---|---|---|
| R-1, R-10 | **Tenues** : 39 tests d'aujourd'hui verts sans y toucher, 29 tests neufs. 57 mutations : 54 font échouer au moins un test, 3 sont attendues sans effet (deux l'étaient déjà dans les listes de la 03 et de la 06, une est neuve : voir sous le tableau) | [passage 4](b-regles-passage4.log) |
| R-1b | **Tenue, au quatrième passage**, avec deux éléments reconstitués : la provenance de la fermeture des sources, et la liste revue de l'époque (la tâche de prefetch de ce deb a été retirée le 06/12). Avec la liste d'aujourd'hui, ce deb est refusé, avant comme après la règle | [passage 3](b-regles-passage3.log), [passage 4](b-regles-passage4.log) |
| R-2 à R-9 | **Tenues** | [passage 4](b-regles-passage4.log) |
| T-1 | **Tenue** : `df740531`, recette lue dans la pipeline rendue | [journal](b-taches-construire-caddy.log) |
| T-2, T-3, T-4, T-7 | **Tenues** : refus avant construction. Taille 2048 lue par la tâche ; trop petite pour construire | [refus](b-taches-refus-passage2.log), [2048](b-taches-construire-statique-2048.log) |
| T-5, T-5b | **Non tenues telles qu'écrites** (`sbuild-debian13`), tenues avec une autre image de build : voir plus bas | [échec](b-taches-construire-statique.log), [statique](b-taches-construire-statique-passage2.log), [dynamique](b-taches-construire-dynamique-passage2.log), [témoin](b-taches-construire-sans-glibc-passage2.log) |
| T-6 | **Tenue** | [journal](b-taches-preparer-passage2.log) |
| T-8 | **Tenue** : même image, 2 082 Mo au lieu de 3 497 | [journal](b-taches-construire-une-etape-passage3.log) |
| Déclaration | 14 tests d'aujourd'hui et 18 neufs, 12 mutations ; caddy relu à l'identique | [passage 2](b-declaration-passage2.log) |

La mutation neuve sans effet retire le refus « `attendu_tache` absente » : la comparaison des tâches refuse aussi ce cas. La condition reste pour son message. R-10 (« au moins un test échoue ») n'est donc pas tenue pour elle.

## Ce que l'étape a appris

1. **L'image de build prévue ne convient pas, et la note se trompait.** `sbuild-debian13` n'a pas `gcc` dans sa racine : il est dans `opt/sbuild/trixie-amd64.tar`, le système que `sbuild` déplie. De plus, l'image dépasse le tmpfs de 4 Go.
   - **Remplacée** par une image dont cette archive est l'unique couche, octet pour octet ([image-c.py](../image-c.py)) : `30e1283a`. L'empreinte de la couche, `6e91a3c7`, est celle que la 07d avait déjà mesurée.
   - Elle contient gcc 14, make et Go, **pas python3**, que le Makefile de valkey cherche : à regarder à l'étape C.
   - **À l'étape D, elle devra être publiée dans Zot** : une écriture de plus à demander.
2. **La place est la vraie limite de la tâche commune.** BuildKit recopie l'image de build à chaque étape de la recette (mode `native`). Cinq lignes de C prennent 3,5 Go sur 4 avec une recette ordinaire. Écrire la recette en une seule étape, sources montées et non copiées, ramène à 2,1 Go sans changer l'image. valkey n'est pas mesuré.
3. **`preparer-entrees` devient commune elle aussi** : deux tâches à signer, aucune propre à une application.

## Ce qui n'est pas prouvé

- Le vrai `ec validate image` avec la politique entière : les signatures sont simulées par le banc, comme à la 21.
- **Tekton** : accepte-t-il un résultat déclaré et non rendu (`FERMETURE_ARTIFACT_INPUTS` quand la fermeture vaut `aucune`), et la transmission de recettes contenant `$(…)` ? Le code de Tekton n'est pas sur l'hôte. Le premier point peut obliger à revoir la tâche ; il passe donc dans un vrai TaskRun **avant** la signature.
- Kata, BuildKit v0.34.1 et la limite de 6 Gi : le banc emploie BuildKit 0.25.2 sans root, sans limite de mémoire.

## Ce que l'étape D devra changer d'un seul tenant

Une fois la règle posée, **caddy est refusé si l'appel à `ec` ne passe pas les valeurs** (R-4). La règle, la déclaration et tout appel de la porte pour une application déclarée changent donc ensemble. `sample-app`, les deb et les rpm ne sont pas concernés. Relevé dans le dépôt : [caddy-porte-reelle.sh](../../21-applications/caddy-porte-reelle.sh), qui sort du générateur, et [caddy-pose.sh](../../21-applications/caddy-pose.sh).

## Choix à poser : les outils de rejeu

Aujourd'hui, le rejeu de caddy tient à un générateur de 384 lignes, qui recopie en les modifiant les outils de `sample-app`. `rebuild.sh` y nomme caddy, son dépôt et ses options de compilation.

| | 1. Outils communs | 2. Une copie de plus |
|---|---|---|
| Principe | Un seul script. Il lit la recette et l'image de build dans la provenance signée, et les compare à la déclaration | Un second générateur, pour valkey |
| Coût pour la troisième application | Une politique de rejeu | Encore une copie |
| Second contrôle (recompiler hors de BuildKit) | Facultatif, propre à chaque application ; son absence est dite dans l'attestation | À écrire pour chaque application |
| Risque | Un outil de vérification neuf, à éprouver d'abord sur caddy : il doit redonner `df740531` | Aucun outil neuf, mais l'exigence « n'importe quel projet » n'avance pas |

**Avis : outils communs.** Les paramètres sont désormais dans la provenance : c'est la tâche commune qui rend cet outil possible. caddy et `sample-app` gardent leurs outils actuels.

## Écarts

- Quatre passages pour les règles, trois pour les tâches, deux pour la déclaration. Les écarts des premiers passages viennent des bancs ou de tests manquants, sauf T-5. Journaux gardés.
- T-8 et l'image de build dérivée ne figuraient pas dans le plan. T-8 a été prédite avant d'être lancée ; l'image dérivée a été fabriquée une fois avant que son script soit commité.
- Les essais en échec ont été effacés du cache, journaux gardés dans git.
