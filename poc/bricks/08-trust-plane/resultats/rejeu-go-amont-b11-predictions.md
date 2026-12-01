# Rejeu de zéro « go-amont », B11 : variante de s4d3.sh pour les déclencheurs, prédictions (2026-12-01T10:54:52Z)

Après « du coup tu peux continuer ou pas ? », à sec, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte
seul : ni cluster, ni Zot. Le dossier `~/.cache/supply-chain-poc/rejeu-go-amont/b11-banc` est effacé à la fin. Script :
[rejeu-go-amont-b11-banc.sh](rejeu-go-amont-b11-banc.sh). Journal : `rejeu-go-amont-b11-banc.log`, jamais réécrit.

## Pourquoi

Le rejeu actuel pose les déclencheurs du deb avec `s4d3.sh retirer prealables deployer chemins` (`rejeu.sh`, l. 242-245). Sous
(b), `s4d3.sh` ne peut pas tourner tel quel, pour trois raisons :
- au chargement (l. 43-44), il lit `$W/s4d-06/pipeline.ref`, écrit par `s4d.sh taches`, et refuse s'il manque ;
- `deployer` (l. 246) et `chemins` (l. 279) relisent le PipelineRun `s4d-deb-1` de S4d comme référence de spec ;
- `DEB_DIGEST` (l. 45) est le deb de la 06 (`60f25f5c`), attendu dans les résultats et les enveloppes de `chemins`.

La 07d n'a pas posé ses déclencheurs avec `s4d3.sh`. Elle a fait basculer le gabarit en service avec
`declencheurs-go-4.sh`, une étape relative à un état existant, que le rejeu n'aura pas. La forme proposée est une variante
de `s4d3.sh` produite par le script frère, avec trois substitutions de texte :
1. `PIPE_DEB` devient la constante `8ca3739a` (pipeline 1.0.0-4) ;
2. `DEB_DIGEST` devient `17cc214b` ;
3. `s4d-deb-1` devient `s6-07d-deb4-1`, le premier PipelineRun de B10.

La 07d a mesuré que le PipelineRun produit par le gabarit, au nom de `el-forgejo` comme de `rattrapage-deb`, a la même spec
que `s6-07d-deb4-1` (`declencheurs-go-4-sec-2.log`, l. 30 et 37). L'étape `porte` de `s4d3.sh` relève de B14.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (3) | entrées | `s4d3.sh` égal à HEAD ; image du rattrapage `…/plateforme/rattrapage@sha256:c3992728…` dans `politique.sh` et dans `declencheurs-go-4.sh` |
| V (4) | variante | occurrences remplacées « 1 1 7 » ; diff de 9 lignes retirées et 9 ajoutées ; syntaxe valide ; plus aucune trace de `s4d-06`, `s4d-deb-1` ni `60f25f5c` |
| R (4) | rendu de `declencheur.yaml` | la commande de rendu est présente telle quelle dans les deux scripts ; aucune variable restante hors commentaires ; le rendu cite `8ca3739a` et l'image du rattrapage |
| E (2) | mesures de la 07d | « spec admise = spec de s6-07d-deb4-1 : 0 » pour `el-forgejo` et pour `rattrapage-deb` |

Bilan prédit : 13 OK, 0 KO. Durée : une seconde. Place : moins de 1 Mio.

## Critère

- 13 OK : la forme de B11 est tenue à sec. B11 = la variante, avec `retirer prealables deployer chemins`, jouée après B10 (qui
  crée `s6-07d-deb4-1`). La pipeline signée et le deb ne changent pas.
- Un compte de remplacements différent : la variante touche plus, ou moins, que prévu, et le diff est à relire avant tout usage.
- Un KO en E : la référence `s6-07d-deb4-1` n'est pas justifiée par une mesure, et la forme est à revoir.

Non couvert : `deployer` et `chemins` eux-mêmes (webhook de Forgejo, CronJob, Chains, enveloppes « +4 » sur `17cc214b`) et
`porte`, qui relève de B14.
