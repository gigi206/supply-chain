# Réserve « scan planifié » de la 07c : relevé des Jobs gardés, prédictions (2026-11-26T13:40:03Z)

Après « continue », sans accord nouveau : relevé en lecture seule, passage unique, borné. Rien n'est écrit dans le
cluster ; aucun Event n'est lu.

## Pourquoi

La clôture de la 07c garde la réserve « scan planifié » : les passages planifiés de 09:30 UTC des 25 et 26/11 sur
`f5e6bcb0` ne sont vus qu'indirectement, par `kpi_scan_timestamp_seconds` dans les seuils n° 3 à 8 de la 20.
Kubernetes garde peut-être encore les Jobs ; leur historique tourne à chaque passage.

## Méthode

Script : [scan-planifie.sh](../scan-planifie.sh), `kubectl get` seulement, kubeconfig du PoC.
- CronJob : calendrier, suspension, limites d'historique, `lastScheduleTime`.
- Tous les Jobs de l'espace `scan` : propriétaire, annotation de lancement manuel, début, fin, réussite, cible `IMAGE`.
- Pour chaque passage, le Job au nom que le contrôleur donne (minutes depuis l'époque) : `scan-sample-app-29926650`
  (25/11 09:30Z) et `scan-sample-app-29928090` (26/11 09:30Z) ; si son pod existe encore, ses lignes `SCAN|` et `PUBLIE|`.

## Prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| Q1 | CronJob | non suspendu, `lastScheduleTime` = 2026-11-26T09:30:00Z |
| Q2 | Job du 26/11 | présent, créé par le CronJob (controller), non manuel, réussi, cible `f5e6bcb0` ×3, fin entre 09:31:30Z et 09:33:00Z (seuil n° 6 : 09:32:09Z) |
| Q3 | pod du 26/11 | présent ; une ligne `SCAN|` sur `f5e6bcb0`, 5 vulnérabilités, 0 KEV ; une ligne `PUBLIE|` |
| Q4 | Job du 25/11 | non tranché : il dépend de la limite d'historique et des Jobs manuels de la 07c qui comptent peut-être avec lui. S'il est présent, mêmes attendus que Q2 (fin vers 09:32:07Z) |

## Critère

- Q2 tenue (et Q3 si le pod existe) : la réserve est retouchée pour le 26/11, avec la preuve archivée ici.
- Q4 : même chose pour le 25/11 s'il est présent ; sinon le 25/11 reste vu indirectement.
- Job absent ou non créé par le CronJob : la réserve reste telle quelle. Rien n'est relancé, aucun Job n'est créé.

## Résultat (note de 2026-11-26T13:41:14Z)

Passage unique : [journal](scan-planifie.log), 13:40:44Z, dépôt `9dda3cfc`, **14 cas, 0 écart**. Lecture seule.

| N° | Mesuré |
|---|---|
| Q1 | tenu : non suspendu, `lastScheduleTime` 2026-11-26T09:30:00Z (limites d'historique : 3 succès, 3 échecs) |
| Q2 | tenu : `scan-sample-app-29928090`, créé par le CronJob, non manuel, réussi, cible `f5e6bcb0` ×3, fin 09:32:17Z |
| Q3 | tenu : pod présent, `SCAN|` sur `f5e6bcb0` (5 vulnérabilités, 0 KEV, 5 écartées par un VEX), `PUBLIE|` (referrer `d4863b91`) |
| Q4 | présent et conforme : `scan-sample-app-29926650`, fin 09:32:16Z, mêmes lignes (referrer `1bb6d52b`) |

Conclusion selon le critère : la réserve « scan planifié » de la 07c est **levée** pour les 25 et 26/11 (formulation
retouchée, voir plus bas). Les heures de scan des
seuils de la 20 (09:32:07Z et 09:32:09Z) précèdent la fin des Jobs de 9 et 8 s.

Limite : le relevé lit l'état gardé par Kubernetes à 13:40:44Z ; ces Jobs disparaîtront avec la rotation de
l'historique. Le journal archivé ici en est la trace.

Heures : 13:37:33Z à 13:41:14Z (lecture, prédiction, script, passage, note).

Retouche après relecture du conseiller (note de 2026-11-26T13:43:02Z) : la note disait l'origine CronJob « lue sur le Job
(`ownerReferences`, annotation absente) ». Ce champ ne distingue rien : lancement par le calendrier lu sur quatre faits : nom égal à la minute planifiée, début à 09:30:00Z conforme à `30 9 * * *`, `lastScheduleTime` du 26/11 à 09:30:00Z, aucune annotation de lancement manuel (lecture par absence). `ownerReferences` (`controller=true`) ne distingue rien : le Job manuel `scan-sample-app-07c-vex-141026` le porte aussi. Le contrôle « créé par le CronJob
(controller) » du script (Q2, Q4) ne prouve donc que l'appartenance au CronJob, pas le lancement planifié. Aucune relance.
Heures : plus 13:43:02Z pour la retouche, depuis 13:41:14Z.
