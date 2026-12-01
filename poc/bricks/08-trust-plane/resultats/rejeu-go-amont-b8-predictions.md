# Rejeu de zéro « go-amont », B8 : reprise de la phase pipeline de fermeture-go.sh, prédictions (2026-12-01T10:20:28Z)

Après « continue », à sec, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte seul : ni cluster, ni Zot,
ni réseau. Le dossier `~/.cache/supply-chain-poc/rejeu-go-amont/b8-banc` est effacé à la fin. Le banc lit en témoins, en
lecture seule, quatre fichiers de `~/.cache/supply-chain-poc/07d/fermeture-go`. Le script frère, lui, ne les lira pas.
Script : [rejeu-go-amont-b8-banc.sh](rejeu-go-amont-b8-banc.sh). Journal : `rejeu-go-amont-b8-banc.log`, jamais réécrit.

## Pourquoi

B8 republie la fermeture deb `builds/fermetures/sample-app-deb@e47f8719`. La pipeline signée `sample-app-deb` (`8ca3739a`,
B5d) la référence par digest. Sa reproductibilité est déjà mesurée trois fois :
- elle a été prédite sur l'hôte avant tout lancement (fermeture en service `bb7599a2` sans les 4 paquets Go, `fermeture-predite`) ;
- elle a été publiée à l'identique par deux PipelineRuns successifs (`fermeture-go-pipeline.log`, l. 19 et 37, 0 écart).

`publier-fermeture` pousse par digest seulement (`case $DEPOT in *@*|*:*:*` refuse un tag) : aucun tag n'est en jeu.

Le script frère ne peut pas appeler `fermeture-go.sh pipeline` tel quel. L'étape lit `pipeline.ref` et `fermeture-predite`
sous `07d/fermeture-go`, y écrit, et écrit son journal dans `07d/resultats`. La forme reprend celle de B7 :
- le script frère extrait par texte `pr_json`, `fin_pr`, `attendu`, `mesure` et `etape_pipeline` ;
- `T` pointe vers son propre dossier, où il écrit `pipeline.ref` (`83169ee0`) et `fermeture-predite` (`e47f8719`) ;
- aucune ligne n'est retirée : rien ne dépend de la 06.

Des fonctions de même nom existent dans B7. Le banc compare leurs textes, pour savoir si le script frère doit isoler chaque
étape dans un sous-shell.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (3) | entrées | `fermeture-go.sh` égal à HEAD ; témoins `pr-s6-07d-fermeture-1.json` `b6b085ac…` et `-2.json` `5e83d709…` (relevés à 10:19Z, avant ce fichier) |
| B (5) | fonctions extraites | les 5 contenues telles quelles |
| C (3) | PipelineRuns rendus | égaux (jq -S) aux deux de la 07d ; bundle = `…prefetch-deb-sample-app@sha256:83169ee0…` |
| D (1) | chemins sous `$T` dans `etape_pipeline` | `$pr.digest`, `$t.log`, `fermeture-predite`, `pipeline.ref`, `pr-$pr.json` |
| E (2) | fermeture publiée (journal) | `e47f8719…` pour les deux PipelineRuns |
| F (2) | témoins de la 07d | `pipeline.ref` = `83169ee0`, `fermeture-predite` = `e47f8719` |
| G (2) | fonctions de même nom que B7 | textes différents : `pr_json`, `fin_pr`, `etape_pipeline` ; identique : `mesure` |

Bilan prédit : 18 OK, 0 KO. Durée : quelques secondes. Place : moins de 1 Mio.

## Critère

- 18 OK : la forme de B8 est tenue à sec. Le script frère exécute B7 et B8 chacun dans un sous-shell, avec les fonctions de son
  propre script. Sinon, les définitions de B8 écraseraient celles de B7.
- Un KO en C : le PipelineRun du rejeu ne serait pas celui qui a publié `e47f8719`, et la forme est à revoir.
- Un KO en G : c'est un constat. L'isolement en sous-shell reste requis dès qu'un seul texte diffère.

Non couvert : les PipelineRuns eux-mêmes (snapshot.debian.org au 20261105T000000Z, 158 paquets), Chains et le vrai Zot.
Prérequis : B1 (amorce `7378260c`, lue par `prefetch-deb`), B5a (`4dac0609`, `83169ee0`) et la plateforme (`7fa92ad3`, F2 de
la 03). La sortie de `prefetch-deb` est déjà posée par la 08c (B6).

## Résultat (note de 2026-12-01T10:21:07Z)

Passage unique lancé à 10:20:49Z sur le dépôt `96bdcb66`. Journal : [rejeu-go-amont-b8-banc.log](rejeu-go-amont-b8-banc.log).
Bilan : 18 OK, 0 KO, sortie 0, comme prédit. Le dossier du banc est effacé.

- B : les 5 fonctions sont extraites telles quelles. `etape_pipeline` fait 28 lignes.
- C : les deux PipelineRuns rendus par le script frère, avec son dossier et la constante `83169ee0`, sont identiques
  (jq -S) à ceux qui ont publié `e47f8719`.
- D : `etape_pipeline` ne lit sous `$T` que `pipeline.ref` et `fermeture-predite`. Le script frère écrit les deux
  depuis des constantes.
- E et F : `e47f8719` est confirmé par les deux PipelineRuns et par la prédiction archivée.
- G : `pr_json`, `fin_pr` et `etape_pipeline` diffèrent de ceux de B7 ; `mesure` est identique.

Verdict : **forme de B8 tenue à sec.** Le script frère exécute B7 et B8 chacun dans un sous-shell, qui charge les fonctions de
son script d'origine. Variables à définir : `PRS` (`s6-07d-fermeture-1 s6-07d-fermeture-2`), `ECARTS=0` et `ACCORD`.
`signe` vient de `commun.sh`. Les PipelineRuns eux-mêmes ne sont pas mesurables à sec.
