# Rejeu de zéro « go-amont », B10 : reprise de la phase pipeline de construction-go-4.sh, prédictions (2026-12-01T10:37:50Z)

Après « on est obligé d'attendre pour faire la suite ? » (non : seul le relevé du scan planifié attend 11:15Z), à sec. Un
seul passage, sur l'hôte seul : ni cluster, ni Zot, ni réseau. Le dossier `~/.cache/supply-chain-poc/rejeu-go-amont/b10-banc`
est effacé à la fin. Le banc lit en témoins, en lecture seule, deux PipelineRuns archivés dans
`~/.cache/supply-chain-poc/07d/construction-go-4` ; le script frère ne les lira pas. Script :
[rejeu-go-amont-b10-banc.sh](rejeu-go-amont-b10-banc.sh). Journal : `rejeu-go-amont-b10-banc.log`, jamais réécrit.

## Pourquoi

B10 reconstruit le deb `builds/sample-app-deb@17cc214b`, cible du scan, du VEX, de la VSA et de la porte (B12 à B14). Le même
artefact a déjà été obtenu quatre fois :
- par le pod d'essai (`deb-go-4-analyse.log`) ;
- par deux PipelineRuns (`construction-go-4-pipeline.log`, l. 44 et 88, 0 écart) ;
- par le rattrapage des déclencheurs (`declencheurs-go-4-reconstruire.log`).

Différences avec B7 et B8 :
- `pr_json` ne lit rien sous `$T`. Le bundle `PIPEGO` (`8ca3739a`), `COMMIT` (`6391fd43`) et `DEPOT_GIT` sont des
  constantes du script.
- `etape_pipeline` copie le journal de `construire` dans `$R/construction-go-4-pipeline$SUF-$i-construire.log`, puis le relit.
  Dans le script frère, `R` doit pointer vers son propre dossier, sinon il écrirait dans `07d/resultats`.
- Aucune ligne n'est à retirer.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (3) | entrées | `construction-go-4.sh` égal à HEAD ; témoins `pr-s6-07d-deb4-1.json` `c6d060de…` et `-2.json` `13572cb5…` (relevés à 10:37Z, avant ce fichier) |
| B (5) | fonctions extraites | les 5 contenues telles quelles |
| K (5) | constantes | `PIPEGO`, `DIGEST_ATTENDU`, `COMMIT`, `DEPOT_GIT` et `PRS` présentes une fois chacune |
| C (2) | PipelineRuns rendus | égaux (jq -S) aux deux de la 07d |
| D (2) | chemins | sous `$T` : `$pr.digest`, `$t.log`, `pr-$pr.json` ; sous `$R` : le journal de `construire` seulement |
| E (4) | artefact | `17cc214b` dans les deux PipelineRuns, le rattrapage et l'essai |
| G (2) | fonctions de même nom que B8 | textes différents : `pr_json`, `etape_pipeline` ; identiques : `fin_pr`, `attendu`, `mesure` |

Bilan prédit : 23 OK, 0 KO. Durée : quelques secondes. Place : moins de 1 Mio.

## Critère

- 23 OK : la forme de B10 est tenue à sec. Le script frère la joue dans un sous-shell, comme B7 et B8, avec `R` et `SUF`
  pointant vers son propre dossier, et `ACCORD`, `ECARTS=0` et les constantes définis.
- Un KO en C : le PipelineRun du rejeu ne serait pas celui qui a publié `17cc214b`, et la forme est à revoir.
- Un KO en G est un constat sans effet : l'isolement en sous-shell est requis de toute façon.

Non couvert : les PipelineRuns eux-mêmes, Chains et le vrai Zot. Le commit `6391fd43` doit être dans le Forgejo du rejeu
(reproduit par `rejeu.sh`, `rejeu-un-trait-1.log`, l. 486). Prérequis : B3 (`50dc73f7`), B5a, B5c, B5d, B6, B7 (`627a3614`),
B8 (`e47f8719`) et B9 (`d4b7f14c`).
