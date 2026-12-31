# Étape B : résultats

Hôte seul, sans réseau, le 31/12/2026. Plan et prédictions : [b-predictions.md](b-predictions.md). Rien n'est appliqué ni signé : `porte.rego`, `applications.py` et `applications/caddy.json`, en vigueur, sont inchangés.

## Réponse au point d'arrêt

**La règle lie la recette à l'application**, sur des provenances réelles ou modifiées. Aujourd'hui, la porte admet la source de caddy construite par une autre tâche approuvée (réserve 1 de la 21) ; avec la règle, elle la refuse. **La tâche commune redonne caddy au bit près.** R-5, R-7 et T-1 tiennent : le choix 2 n'a pas à être reposé.

**Un trou trouvé par la relecture, mesuré puis fermé (R-11).** La première version de la règle exemptait `builds/sample-app` par son nom. Une image `sample-app` construite par la tâche commune, avec une recette quelconque, était donc **admise à tort** ([passage 5](b-regles-passage5.log)). L'exemption ne vaut plus dès que la construction reçoit une recette ou une image de build. Reste ouvert : `sample-app` construite par une autre tâche approuvée, sans recette reçue, n'est toujours pas jugée sur sa recette, comme aujourd'hui (R-12, mesuré avec la tâche de caddy, [passage 8](b-regles-passage8.log)) ; il faudrait la déclarer. L'exemption tient aussi au nom de trois paramètres : une future tâche approuvée qui recevrait sa recette sous un autre nom y échapperait. Une exemption par empreintes de tâches serait plus solide, à proposer avec l'accord de politique de l'étape D.

| N° | Verdict | Preuve |
|---|---|---|
| R-1, R-10 | **Tenues** : 39 tests d'aujourd'hui verts sans y toucher, 30 tests neufs. 62 mutations : 59 font échouer au moins un test, 3 sont attendues sans effet (deux l'étaient déjà dans les listes de la 03 et de la 06, une est neuve : voir sous le tableau) | [passage 7](b-regles-passage7.log) |
| R-1b | **Tenue, au quatrième passage**, avec deux éléments reconstitués : la provenance de la fermeture des sources, et la liste revue de l'époque (la tâche de prefetch de ce deb a été retirée le 06/12). Avec la liste d'aujourd'hui, le banc refuse, avant comme après la règle. Cela vaut pour la seule provenance de fermeture gardée sur l'hôte, pas pour le deb en service : la tâche neuve a refait la même fermeture depuis | [passage 3](b-regles-passage3.log), [passage 7](b-regles-passage7.log) |
| R-2 à R-9 | **Tenues** | [passage 7](b-regles-passage7.log) |
| R-11 | Prédiction tenue (admise à tort), puis corrigée : refusée | [passage 5](b-regles-passage5.log), [passage 7](b-regles-passage7.log) |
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
   - **À l'étape D, elle devra être publiée dans Zot** : une écriture de plus à demander. Aujourd'hui, la préparation et les outils de rejeu comparent l'empreinte de l'image de build et ne vérifient pas de signature sur elle (lu). Elle n'aura donc pas de provenance propre. En échange, `image-c.py` est déterministe : le rejeu peut la refaire depuis l'image signée `627a3614`.
2. **La place est la vraie limite de la tâche commune.** BuildKit recopie l'image de build à chaque étape de la recette (mode `native`). Cinq lignes de C prennent 3,5 Go sur 4 avec une recette ordinaire. Écrire la recette en une seule étape, sources montées et non copiées, ramène à 2,1 Go sans changer l'image. valkey n'est pas mesuré.
3. **`preparer-entrees` devient commune elle aussi** : deux tâches à signer, aucune propre à une application.

## Ce qui n'est pas prouvé

- Le vrai `ec validate image` avec la politique entière : les signatures sont simulées par le banc, comme à la 21.
- **Tekton** : accepte-t-il un résultat déclaré et non rendu (`FERMETURE_ARTIFACT_INPUTS` quand la fermeture vaut `aucune`), et la transmission de recettes contenant `$(…)` ? Le code de Tekton n'est pas sur l'hôte. Aucune autre tâche ni résultat de la pipeline ne lit ce résultat absent (lu dans le modèle), ce qui écarte le cas le plus courant d'échec. Le premier point peut obliger à revoir la tâche ; il passe donc dans un vrai TaskRun **avant** la signature.
- Kata, BuildKit v0.34.1 et la limite de 6 Gi : le banc emploie BuildKit 0.25.2 sans root, sans limite de mémoire.

## Ce que l'étape D devra changer d'un seul tenant

Une fois la règle posée, **caddy est refusé si l'appel à `ec` ne passe pas les valeurs** (R-4). La règle, la déclaration et tout appel de la porte pour une application déclarée changent donc ensemble. `sample-app` en service, les deb et les rpm ne sont pas concernés. Relevé dans le dépôt, à revoir à l'étape D :

- le Job de la porte ([porte-job.yaml](../../08-trust-plane/politique/porte-job.yaml)) et la fonction `juger` de `politique.sh`, qui n'ont pas d'emplacement pour ces valeurs ;
- pour caddy : `caddy-porte-reelle.sh` (généré), `caddy-pose.sh` et `caddy-plateforme.sh` ;
- **les essais sur des images d'un autre nom**, par exemple `builds/essai-webhook` et le fork ([declencheur.sh](../../01-forgejo-sync/declencheur.sh), [bascule.sh](../../03-deps-closure/bascule.sh), 07a) : elles seront refusées aussi par la règle neuve, et le motif attendu par ces scripts changera.

## Choix à poser : les outils de rejeu

Aujourd'hui, le rejeu de caddy tient à un générateur de 384 lignes, qui recopie en les modifiant les outils de `sample-app`. `rebuild.sh` y nomme caddy, son dépôt et ses options de compilation.

| | 1. Outils communs | 2. Une copie de plus |
|---|---|---|
| Principe | Un seul script. Il lit la recette et l'image de build dans la provenance signée, et les compare à la déclaration | Un second générateur, pour valkey |
| Coût pour la troisième application | Une politique de rejeu | Encore une copie |
| Second contrôle (recompiler hors de BuildKit) | Facultatif, propre à chaque application ; son absence est dite dans l'attestation | À écrire pour chaque application |
| Risque | Un outil de vérification neuf. **Le vrai caddy ne peut pas l'éprouver** : sa provenance porte la recette dans la tâche, pas en paramètre, et le seuil interdit d'en publier une neuve. Éprouvé d'abord sur l'hôte avec la pipeline de caddy rendue, comme T-1 ; premier vrai passage : valkey | **Du code de vérification neuf aussi** : les outils de caddy exigent une fermeture, nomment l'image de build de Go, lisent sa version et recompilent par `go build` ([verifier_image.py](../../21-applications/rejeu-caddy/verifier_image.py), [rebuild.sh](../../21-applications/rejeu-caddy/rebuild.sh), lus). valkey n'a rien de tout cela : ces parties seraient à réécrire, pour lui seul |

**Avis : outils communs**, confirmé par le conseiller le 31/12 sur ce choix précis, sous les conditions ci-dessous. Les paramètres sont désormais dans la provenance : c'est la tâche commune qui rend cet outil possible. caddy et `sample-app` gardent leurs outils actuels : deux chaînes coexisteront.

**Conditions de l'option 1** (conseiller) :

1. Périmètre étroit : recette, image de build et fermeture lues dans la provenance. Les outils de caddy et de `sample-app` ne changent pas. Pas de second contrôle hors de BuildKit pour valkey ; l'attestation le dit.
2. Même lecture que la porte : paramètres du TaskRun contenu dans la provenance du PipelineRun, texte de la recette recalculé contre son empreinte, puis comparé à la déclaration. Le Dockerfile du dépôt ne sert jamais.
3. Témoins sur l'hôte avant toute VM : `df740531` redonné avec la pipeline rendue de caddy ; refus d'une recette modifiée, d'une autre image de build, et d'une fermeture présente quand « aucune » est déclarée.
4. Attestation lue par la porte : [vsa.sh](../../08-trust-plane/politique/porte/vsa.sh) contrôle le type, le sujet, l'identité du vérificateur et le résultat, pas la politique de rejeu ni les niveaux (lu). Garder ces quatre valeurs évite de toucher à la porte. Sinon, accord à part.
5. Repli : si les témoins de l'hôte ne tiennent pas dans les 6 h de l'étape E, retour à une copie, inscrite comme réserve.

## Écarts

- Huit passages pour les règles, quatre pour les tâches, deux pour la déclaration. Les écarts viennent des bancs ou de tests manquants, sauf T-5 (image de build) et R-11 (règle). Journaux gardés.
- Cinq constructions en échec avaient laissé leur démon BuildKit et environ 12 Go de tmpfs en mémoire, signalés par une autre session. Arrêtés à 15:17 UTC ; le banc arrête désormais son démon en cas d'échec ([essai](b-taches-construire-statique-1500-passage4.log), échec voulu).
- `opa fmt` signale la mise en forme du fichier corrigé ; il signale déjà le fichier en vigueur. Non repris.
- T-8 et l'image de build dérivée ne figuraient pas dans le plan. T-8 a été prédite avant d'être lancée ; l'image dérivée a été fabriquée une fois avant que son script soit commité.
- Bilan relu par le conseiller après `551dec6d` ; corrections, règle comprise, relues par lui après `24e4eb18`. Ce qui a suivi (R-12, tableau et conditions des outils de rejeu) ne l'est pas.
- Les essais en échec ont été effacés du cache, journaux gardés dans git.
