# Rejeu de zéro « go-amont », B7 : reprise de la phase pipeline de pipeline-go.sh, prédictions (2026-12-01T09:22:16Z)

Après « continue », à sec, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte seul : ni cluster, ni Zot,
ni réseau. Dossier `~/.cache/supply-chain-poc/rejeu-go-amont/b7-banc`, effacé à la fin. Le banc lit en témoins, en lecture
seule, deux fichiers et un PipelineRun archivé de `~/.cache/supply-chain-poc/07d/pipeline-go`. Le script frère, lui, ne les
lira pas. Script : [rejeu-go-amont-b7-banc.sh](rejeu-go-amont-b7-banc.sh). Journal : `rejeu-go-amont-b7-banc.log`, jamais
réécrit.

## Pourquoi

B7 reconstruit le builder `builds/builders/sbuild-debian13@627a3614`, que la tâche signée `construire-deb` (`fc29f221`, B5c)
référence par digest. La reproductibilité de ce digest est déjà mesurée par deux constructions indépendantes : l'essai de
l'étape 4 l'a prédit (`builder-go-essai-construire.log`, l. 36), puis le PipelineRun de l'étape 5 l'a publié
(`pipeline-go-pipeline.log`, l. 56, 0 écart). `publier-image` pousse par digest seulement, sans tag : la question des tags ne
touche pas l'image produite.

Le script frère ne peut pas appeler `pipeline-go.sh pipeline` tel quel :
- l'étape lit `pipeline.ref` et `builder-sbuild.bundle-predit` sous `07d/pipeline-go`, et y écrit ;
- elle écrit son journal dans `07d/resultats` ;
- E12 exige que `749d746c` (le builder de S4a) soit toujours servi, or (b) ne le reconstruit plus : E12 serait un écart, et
  l'étape échouerait.

La forme proposée est donc la suivante. Le script frère extrait par texte `pr_json`, `fin_pr`, `val`, `mesure`, `borne` et
`etape_pipeline`, avec `T` pointant vers son propre dossier. Il y écrit `pipeline.ref` et `builder-sbuild.bundle-predit`
depuis la constante `271dbb2f`. Il exécute ensuite `etape_pipeline` sans les deux lignes d'E12. Le banc vérifie cette forme.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (2) | entrées | `pipeline-go.sh` égal à HEAD ; témoin `pr-s5-07d-builder-1.json` : sha256 `5b509ad8…` (relevé à 09:20Z, avant ce fichier) |
| B (6) | fonctions extraites | les 6 contenues telles quelles dans `pipeline-go.sh` |
| C (2) | PipelineRun rendu | égal (jq -S) à celui de la 07d ; bundle = `…builder-sbuild@sha256:271dbb2f…` |
| D (3) | variante sans E12 | 1 ligne nomme E12 ; diff = 2 lignes retirées, 0 ajoutée ; syntaxe bash valide |
| E (7) | attendus E2 à E7 | chacun égal à la valeur mesurée en service (`pipeline-go-pipeline.log`, lignes OK) |
| F (2) | témoins de la 07d | `pipeline.ref` et bundle prédit égaux à la constante `271dbb2f` |

Bilan prédit : 22 OK, 0 KO. Durée : quelques secondes. Place : moins de 1 Mio.

## Critère

- 22 OK : la forme de B7 est tenue à sec. Le script frère porte les fonctions extraites et la variante sans E12. E1 (Kata
  seulement pour `construire`, nœud sc-build, PipelineRun Succeeded), E6 (`627a3614`), les bornes E8 et E9 (Chains) restent
  actifs au rejeu.
- Un KO en C : le PipelineRun du rejeu ne serait pas celui qui a produit `627a3614`, et la forme est à revoir.
- Un KO en E : un attendu du script diffère de ce qui a été mesuré. C'est un constat, sans correction après coup.

Non couvert : le PipelineRun lui-même (Kata, snapshot.debian.org au 20261105T000000Z, construction), Chains et le vrai Zot.
B7 dépend en amont de B4 (archive Go), B5a et B5b (tâches et pipeline), B6 (`builder-sans-sortie`) et B1 (amorce
`7378260c`).

## Résultat (note de 2026-12-01T09:22:56Z)

Passage unique lancé à 09:22:40Z sur le dépôt `81483ea3`. Journal : [rejeu-go-amont-b7-banc.log](rejeu-go-amont-b7-banc.log).
Bilan : 22 OK, 0 KO, sortie 0, comme prédit. Le dossier du banc est effacé.

- B : les 6 fonctions sont extraites telles quelles. `etape_pipeline` fait 49 lignes.
- C : le PipelineRun rendu par le script frère, avec son propre dossier et la constante `271dbb2f`, est identique (jq -S) à
  `s5-07d-builder-1`, celui qui a publié `627a3614`.
- D : la variante n'enlève que les deux lignes d'E12, et sa syntaxe est valide.
- E : les attendus E2 à E7 du script sont exactement les valeurs mesurées en service.
- F : les témoins de la 07d portent bien la constante `271dbb2f`.

Verdict : **forme de B7 tenue à sec.** Variables qu'`etape_pipeline` lit et que le script frère doit définir : `PR`
(`s5-07d-builder-1`, ou un nom neuf à fixer à l'écriture), `IMAGE`, `GO_SHA`, `ECARTS=0` et `ACCORD`. `commun.sh`
fournit `attendu`, `purger_pr`, `signe`, `REG_HOTE` et `P`. La reproductibilité de `627a3614` repose sur les deux
constructions archivées (essai et PipelineRun). Elle n'est pas remesurée ici.
