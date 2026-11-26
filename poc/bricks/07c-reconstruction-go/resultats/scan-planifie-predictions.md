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
