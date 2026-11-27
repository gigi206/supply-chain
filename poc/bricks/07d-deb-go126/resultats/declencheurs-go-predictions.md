# Prédictions de declencheurs-go.sh (07d, étape 7, partie déclencheurs)

Écrites le 2026-11-27T08:31:17Z (heure lue par `date -u`), avant tout lancement. Script : `declencheurs-go.sh`. Modèle : `s4d3.sh` de la 06, non modifié.

Bascule visée : le TriggerTemplate `declencheurs/sample-app-deb`, lu par les deux chemins (Trigger `sample-app-deb-push` et CronJob `rattrapage-deb`), passe du bundle de pipeline `ed471138` (06, deb `60f25f5c`) à `517161f1` (07d, deb `734e2abd`). Le gabarit ne passe que `commit` et `depot` : rien d'autre ne change.

## sec (lecture et dry-run serveur, rien n'est créé)

- S1 : gabarit en service sur `ed471138` ; Trigger vers `sample-app-deb` ; `GABARIT=declencheurs/sample-app-deb`.
- S2 (témoin) : `declencheur.yaml` de la 06 rendu avec `ed471138` = gabarit en service (0 ligne de spec changée, mêmes étiquettes et annotations, même image de rattrapage).
- S3 : rendu avec `517161f1` face au gabarit en service : 2 lignes changées, la ligne du bundle seule (`ed471138` retirée, `517161f1` ajoutée).
- S4 : `kubectl diff` côté serveur : 2 lignes changées hors `generation`, les mêmes ; aucune erreur ni conflit (gestionnaire `kubectl`, celui de l'objet).
- S5 : PipelineRun du gabarit neuf, sous le nom `sample-app-deb-07d-temoin`, admis à blanc au nom de `el-forgejo` et de `rattrapage-deb` ; spec admise = spec de `s6-07d-deb-1` (0 ligne) ; face au PipelineRun en service `sample-app-deb-6391fd43…` : la ligne du bundle seule (2 1 1) ; rien n'est créé.
- S6 : tag `07d` de `tekton/pipelines/sample-app-deb` = `517161f1`.
- S7 : tête de main = `6391fd43…` ; `rattrapage-deb` non suspendu, dernier passage `PRESENT`.
- S8 : 0 PipelineRun en cours.
- S9 : enveloppes de Chains : 4 sur `734e2abd` (deux passages de la 07d), 8 sur `60f25f5c`.
- 0 écart.

## gabarit (accord nommé)

- G0 : objet en service sauvé dans `~/.cache/supply-chain-poc/07d/declencheurs-go/avant.json` ; rendu conforme (2 1 1).
- G1 : bundle `517161f1` ; `generation` + 1 ; gestionnaire `kubectl` seul ; face à `avant.json`, la ligne du bundle seule ; étiquettes et annotations inchangées.
- G2 : Trigger inchangé.
- G3 : le passage suivant du rattrapage répond `PRESENT` sans création ; même UID pour `sample-app-deb-6391fd43…` ; aucun PipelineRun créé dans `builds`.
- 0 écart. Rien n'est construit tant que le PipelineRun de la tête existe.

## reconstruire (accord nommé : cluster, écritures dans le vrai Zot, ssh et sudo sur sc-confiance)

- Refusé de 23:00 à 08:00 UTC.
- R0 : ancien PipelineRun archivé dans `resultats/declencheurs-go-ancien-pr.json` (sans motif jeton|token), bundle `ed471138`.
- R1 : `rattrapage-deb` suspendu, aucun passage actif, PipelineRun purgé avec ses TaskRuns (0 restant).
- R2 : CronJob repris ; PipelineRun recréé par le rattrapage (UID neuf, origine `rattrapage`, ligne `CREE|…|commit 6391fd43…|depot …` dans le passage).
- R3 : `True|Succeeded` ; bundle `517161f1` ; spec = `s6-07d-deb-1` (0 ligne) ; TaskRuns 3/3 ; pods `construire|sc-build|kata`, `preparer|sc-build|-`, `publier|sc-build|-` ; artefact `IMAGE_DIGEST=sha256:734e2abd…` (construction reproductible : les deux passages de la 07d ont donné ce digest). Si le digest diffère : arrêt (KO), rien n'est re-pointé, question au propriétaire.
- R4 : PipelineRun signé par Chains ; une création dans l'audit de l'API, `declencheurs:rattrapage-deb 201`.
- R5 : enveloppes 4 → 6 sur `734e2abd` (deux par passage, comme S4d3 : +4 pour deux passages) ; 8 → 8 sur `60f25f5c` ; passage suivant `PRESENT` ; CronJob non suspendu.
- 0 écart.

## Effets attendus hors du script (lus après, pas mesurés par le script)

- KPI de la 20 : `provenances_pipelinerun` de `734e2abd` passe de 2 à 3 au prochain passage de l'exportateur. Aucune règle d'alerte ne porte sur cette série : les deux règles (`alertes-kpi.patch`) portent sur la fraîcheur de l'exportateur et sur `kpi_signatures_refusees`.
- Aucune alerte attendue dans Grafana.
- Loki : la purge, la suspension et la reprise du CronJob ne laissent pas de trace (pas d'audit de l'API dans Loki, réserve déjà notée à l'étape 7) ; les pods du PipelineRun, oui (espace `builds`).

## Réserves écrites d'avance

- La porte n'est pas rejouée par ce script : la provenance de PipelineRun la plus récente de `734e2abd` devient celle du rattrapage.
- Le chemin du webhook n'est pas exercé : aucune livraison de Forgejo. Le Trigger lit le même gabarit, et S5 l'admet à blanc au nom de `el-forgejo`.
- Le rejeu de zéro (`s4d3.sh`, `rejeu.sh`) ramènerait `ed471138` et `60f25f5c` (décision « Variante dans la 07d »).
