# Brique 20 : pose du relevé des dates après le rejeu de zéro « go-amont », prédictions (2026-12-01T20:46:45Z)

**Origine.** Le rejeu de zéro « go-amont » a posé l'exportateur par `kpi-pose.sh pose_rejeu`. Le relevé alors posé ne date pas les 4
clés publiques réécrites par le rejeu : c'est voulu (« clés sans date », en tête de `kpi-pose.sh`). Les clés ont été commitées
(`752d2902`), puis le relevé a été réécrit par `releve-dates.py ecrire` (`9ccd19ad` : 5 clés, 24 pins, 4 lignes `cle` neuves ; voir
[les prédictions du rejeu](../../08-trust-plane/resultats/rejeu-go-amont-predictions.md)). La suite prévue par `kpi-pose.sh` est
« pose ». La procédure est celle d'[e17](e17-predictions.md), reprise telle quelle.

**Accord nommé du propriétaire**, verbatim, à 2026-12-01T20:45:26Z (journal de la session) : « Pose le relevé ». La question
était : « Quelle suite lances-tu : la pose du relevé sur la VM, ton choix sur la 09, ou « Pousse » ? ». La pose lance elle-même
`releve-dates.py verifier` (`controles_hote`, l. 76) ; ssh et sudo sur sc-stockage.

**État d'avant, mesuré** ([e18-grafana-avant.log](e18-grafana-avant.log), lecture de l'auditeur dans Grafana, lue à 20:46:13Z) :
`kpi_cles_non_relevees` vaut 4 ; une seule série `kpi_cle_timestamp_seconds`, celle de `vsa` (`b3e9f64b7d5e`, 1793700136) ;
`sum(kpi_pins_non_releves)` 0 ; `sum(kpi_signatures_refusees)` 0 ; dernier passage de l'exportateur à 2026-12-01T20:36:59Z.

**Lu à sec** : `git diff --stat 3ee95eda..HEAD` (dépôt de la pose e17) sur l'exportateur, le lecteur, les unités, `kpi-pose.sh`,
`releve-dates.py` et `recalcul.py` : vide. Changent seulement les 4 clés publiques (déjà sur la VM depuis `pose_rejeu`, copiées de
l'arbre) et le relevé : sha256 `51801efa8bdb11c8` (contre `c7511f1450b1e9a3` en e17).

| Id | Mesure | Attendu | Confiance |
|---|---|---|---|
| S1 | `kpi-pose.sh sec` ([e18-sec.log](e18-sec.log)) | tenu ; clés de l'arbre différentes de HEAD 0 ; relevé « à jour » ; 12 fichiers ; aucune clé privée ; `dates-git.tsv` `51801efa8bdb11c8` | haute |
| P1 | `kpi-pose.sh pose` ([e18-pose.log](e18-pose.log)) | tenu, 18 contrôles OK et 0 KO, les mêmes qu'en e17 ; exportateur `fc0b8e0d…` et lecteur `2a378718…` installés à l'identique ; « clés sans date : 0 » ; « pins sans date, journal illisible : 0 présentes » | haute |
| G1 | lecture par l'auditeur dans Grafana ([e18-grafana.log](e18-grafana.log), attente d'au plus 600 s) | `kpi_cles_non_relevees` 0 (4 avant) | haute |
| G2 | même lecture | 5 séries `kpi_cle_timestamp_seconds` : `chains` `815d0fbebf2c`, `scanner` `1315a2567f47`, `vex` `89a2e0301160`, `tsa` `0d27011c1732`, toutes à 1796154991 ; `vsa` `b3e9f64b7d5e` à 1793700136 | haute |
| G3 | même lecture | `sum(kpi_pins_non_releves)` 0, `sum(kpi_signatures_refusees)` 0, passage de l'exportateur postérieur au début de la pose | haute |

Sur un écart : rien n'est corrigé, l'écart est relevé, et la suite revient au propriétaire.

## Résultats (note de 2026-12-01T20:47:58Z)

Prédictions et état d'avant commités en `130600c2`.

| Id | Journal | Mesuré |
|---|---|---|
| S1 | [e18-sec.log](e18-sec.log) | conforme : tenu, de 20:46:54Z à 20:47:02Z ; clés différentes de HEAD 0 ; relevé « à jour » ; 12 fichiers ; aucune clé privée ; `dates-git.tsv` `51801efa8bdb11c8` |
| P1 | [e18-pose.log](e18-pose.log) | conforme : tenu, de 20:47:07Z à 20:47:18Z, 18 contrôles OK et 0 KO, les mêmes qu'en e17 ; exportateur `fc0b8e0d…` et lecteur `2a378718…` à l'identique ; « clés sans date : 0 ». Dans le fichier écrit sur la VM, les 5 séries `kpi_cle_timestamp_seconds` prévues en G2 |
| G1 | [e18-grafana.log](e18-grafana.log), lu à 20:47:43Z | conforme : `kpi_cles_non_relevees` 0 (4 avant) |
| G2 | même lecture | conforme : `chains` `815d0fbebf2c`, `scanner` `1315a2567f47`, `tsa` `0d27011c1732`, `vex` `89a2e0301160` à 1796154991 ; `vsa` `b3e9f64b7d5e` à 1793700136 |
| G3 | même lecture | conforme : `sum(kpi_pins_non_releves)` 0, `sum(kpi_signatures_refusees)` 0, passage de l'exportateur à 2026-12-01T20:47:17Z (pose commencée à 20:47:07Z) |

**5 mesures sur 5 conformes.** Les clés du rejeu sont datées dans Grafana. Le panneau du tableau n'a pas été regardé : seules ses
séries ont été lues.
