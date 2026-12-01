# Réserve « scan planifié » de la 07d : relevé du Job du 01/12, prédictions (2026-11-30T23:01:51Z)

Après « continue » (22:59:46Z), sans accord nouveau : préparation à sec, puis relevé en lecture seule, en un seul passage
borné, à lancer après le 2026-12-01 à 11:15Z. Rien n'est écrit dans le cluster et aucun Event n'est lu. Brique close : ces
heures ne s'ajoutent pas au total de la clôture (9 h 47 min 53 s, `07d-carte.md`). Elles sont notées ici à part.

## Pourquoi

À la clôture, la 07d a gardé la réserve « scan planifié ». La cible du CronJob `scan/scan-sample-app-deb` a été portée sur
`17cc214b` en R8d le 30/11, après le passage planifié du jour (11:15Z, sur `734e2abd`). `17cc214b` n'a donc été scanné
que par deux Jobs manuels (`scan-sample-app-deb-07d-200849` et `-vex4-202705`). Le premier passage planifié sur
`17cc214b` a lieu le 2026-12-01 à 11:15Z (`15 11 * * *`, fuseau Etc/UTC).

## Méthode

Script : [scan-planifie.sh](../scan-planifie.sh), copie de la forme de celui de la 07c, avec sa retouche du 26/11. Il
n'utilise que `kubectl get` et `kubectl logs`, avec le kubeconfig du PoC.
- CronJob : suspension, `lastScheduleTime`, cible `IMAGE` des trois conteneurs d'initialisation `analyser`, `attester` et
  `publier`.
- Tous les Jobs de l'espace `scan`, listés pour la trace.
- Le Job au nom que le contrôleur donne, en minutes depuis l'époque : `scan-sample-app-deb-29935395`. Le lancement
  planifié se lit sur quatre faits : le nom égal à la minute planifiée, le début à 11:15:00Z, `lastScheduleTime` et
  l'absence d'annotation de lancement manuel. `ownerReferences` ne prouve que l'appartenance au CronJob (07c, 26/11).
- Si le pod existe encore, ses lignes `SCAN|` et `PUBLIE|`.

Essai à sec de la mécanique (23:01:45Z), en lecture seule, sur une copie dans le scratchpad, sans journal dans le dépôt.
Il a visé le passage du 30/11 (`scan-sample-app-deb-29933955`) : Q1 et les 5 premiers cas de Q2 sont OK. Les 3 cas de
cible (Q2 cible, Q3 `SCAN|`, Q3 `PUBLIE|`) sont KO sur `734e2abd`, comme attendu. Le script repère donc bien une
mauvaise cible.

## Prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| Q1 | CronJob | non suspendu ; `lastScheduleTime` = 2026-12-01T11:15:00Z ; cible `17cc214b` ×3 |
| Q2 | Job `scan-sample-app-deb-29935395` | présent, appartient au CronJob, sans annotation manuelle, début 11:15:00Z, réussi, cible `17cc214b` ×3, fin entre 11:16:30Z et 11:22:00Z |
| Q3 | son pod | présent ; une ligne `SCAN|` sur `17cc214b` : 5 vulnérabilités, 0 KEV, 5 écartées par un VEX (VEX `5639b111`, échéance 2026-12-30T20:26:48Z) ; une ligne `PUBLIE|`, referrer de `17cc214b` |

Bornes de Q2 : la fin la plus courte relevée est celle du 30/11 (11:17:33Z, soit 2 min 33 s). Le Job manuel
`-vex4-202705` a duré 6 min 2 s.

Risque sur Q3 : la base Grype est réimportée chaque jour. Une entrée nouvelle sur chi ou sur stdlib change le compte. Ce
serait alors un écart mesuré, à consigner tel quel, et non une erreur du script.

## Critère

- Q1, Q2 et Q3 tenues : la réserve « scan planifié » de la 07d est levée pour le 01/12, avec la preuve archivée ici.
- Job absent, non planifié ou sur une autre cible : la réserve reste telle quelle. Rien n'est relancé et aucun Job n'est
  créé.
- Q3 en écart sur le compte seulement (Q1 et Q2 tenues) : le passage planifié sur `17cc214b` est prouvé. L'écart de
  compte est consigné et soumis au propriétaire.

Heures : de 22:59:46Z (« continue ») à 23:02:16Z pour la lecture, le script, l'essai à sec, les contrôles et
le commit.

Additif (note de 2026-11-30T23:13:20Z, sur avis du conseiller) : le premier essai n'exerçait que le côté KO des greps de cible. Second
essai, même copie dans le scratchpad, `P` au 30/11 et `B=734e2abd` : 11 cas, 1 écart, le seul attendu (cible du CronJob, qui
vise `17cc214b`). Q2 (6 cas) et Q3 (`SCAN|` à 5 écartées, `PUBLIE|`) passent. Les deux côtés de chaque contrôle sont exercés.

## Résultat (note de 2026-12-01T11:20:58Z)

Passage unique lancé à 2026-12-01T11:20:19Z sur le dépôt `cf886e3c` (script `79330b3a77434b6e`), en lecture seule. Journal :
[scan-planifie.log](scan-planifie.log). Bilan : **11 cas, 0 écart**, sortie 0.

- Q1 : CronJob non suspendu, `lastScheduleTime` 2026-12-01T11:15:00Z, `lastSuccessfulTime` 11:17:01Z, cible `17cc214b` ×3.
- Q2 : Job `scan-sample-app-deb-29935395` présent, à son CronJob (controller), sans annotation de lancement manuel, début
  11:15:00Z, réussi, cible `17cc214b` ×3. Fin à 11:17:01Z, soit 2 min 01 s, dans la fenêtre prédite (11:16:30Z à 11:22:00Z).
- Q3 : pod lisible. `SCAN|` sur `17cc214b` : 5 vulnérabilités, 0 KEV, 5 écartées par un VEX. `PUBLIE|` : rapport
  `builds/scan/sample-app-deb@sha256:77b151ac…`, referrer de `17cc214b`. La base Grype du jour n'a pas changé le compte.

La liste des Jobs de l'espace `scan` montre aussi les deux Jobs manuels du 30/11 sur `17cc214b` (annotation `manual`) et les
trois passages planifiés de `scan-sample-app` (`f5e6bcb0`), sans propriétaire lisible dans la sortie, comme à la 07c.

Verdict : **Q1, Q2 et Q3 tenues. La réserve « scan planifié » de la 07d est levée** pour le 01/12. Le premier passage
planifié sur `17cc214b` est prouvé par le nom, le début, `lastScheduleTime` et l'absence d'annotation manuelle.

Heures : de 2026-12-01T11:20:06Z (notification de fin de l'attente, lue dans le jsonl) à 2026-12-01T11:20:58Z, pour le relevé et la
consignation. Brique close : ces heures restent hors du total de la clôture.
