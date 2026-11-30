# Brique 20 : relevé des dates et relevé de Zot pour le deb `17cc214b` (07d, révision 1.0.0-4, R10), prédictions (2026-11-30T20:54:02Z)

**Origine.** R10 de la [révision 1.0.0-4 de la 07d](../../07d-deb-go126/resultats/revision-4-predictions.md). Le deb 1.0.0-4
`17cc214b` est en service depuis R6-R9. La procédure est celle d'[e16](e16-predictions.md) (27/11, deb `734e2abd`), reprise telle quelle.

**État d'avant, mesuré** ([e17-grafana-avant.log](e17-grafana-avant.log), lecture de l'auditeur dans Grafana, copie du script d'e16
avec une lecture immédiate) :
- `kpi_pins_non_releves` vaut 2 pour `17cc214b` et 0 pour les 5 autres sujets ; la somme vaut 2.
- Le panneau 3 du tableau (« Contrôles de l'exportateur », `sum(kpi_pins_non_releves)`) a un seuil rouge à 1 (JSON du tableau de la
  19b relu). Avec une somme à 2, il devrait être rouge depuis l'arrivée de la provenance de `17cc214b` dans Zot (27/11). Je ne l'ai pas
  regardé. Aucune règle d'alerte du dépôt ne lit `kpi_pins_non_releves` : les deux règles KPI de `19-observabilite/config/regles/alertes.yml`
  sont `KpiPassageEnRetard` et `KpiSignatureRefusee`.
- Les autres KPI voient déjà `17cc214b` : l'exportateur lit Zot à chaque passage. Seul le relevé des dates, versionné, est en retard.

**Mesures à sec faites avant ces prédictions** (scratchpad, non archivées ; les prédictions qui en dépendent sont marquées) :
- `releve-dates.py verifier` : « relevé PÉRIMÉ : 2 ligne(s) différente(s) », code 1.
- Les deux lignes neuves, calculées par le script lui-même sans écrire le fichier :
  - pipeline `8ca3739a…`, datée de 1795792206 (2026-11-27T15:10:06Z, commit `64ba7a02`) ;
  - packaging `d4b7f14c…`, daté de 1795789760 (2026-11-27T14:29:20Z, commit `36b42648`).
  Aucune ligne retirée : les pins de `734e2abd` et de `60f25f5c` restent cités par leurs provenances. Relevé neuf : 5 clés, 34 pins,
  sha256 `c7511f1450b1e9a3`.
- `git diff 8e849e65..HEAD` (dépôt de la pose e16) sur l'exportateur, le lecteur, les unités, les cinq clés publiques, `kpi-pose.sh`,
  `releve-dates.py`, `recalcul.py`, `essai-rejeu.sh` et le relevé : vide.
- `essai-rejeu.sh` : script `ec6ece149147980f`, celui d'e16. Sa ligne 30 attend `0 2`, le nombre de lignes `non-epingle` ; il reste 2.

**Ssh** : aucun dans R1 à R5. `kpi-pose.sh sec` n'appelle pas `sur` (fonctions `controles_hote` et `etape_sec` relues). `essai-rejeu.sh`
met un faux ssh et un faux scp en tête du PATH. `releve-zot.sh` lit Zot en anonyme. La pose (R6) et sa vérification ssh, elles, sont
sur accord nommé.

**Copie modifiée** : [`releve-zot.sh`](../releve-zot.sh) reçoit 4 cas pour `17cc214b`, sur le précédent du 27/11 pour `734e2abd`
(additif daté dans le script, 8 lignes ajoutées, aucune changée) : VEX 1 ; VSA 0 avant le rejeu de la 10 ; au moins un scan ;
provenance SLSA v1 dans le `.att`. `734e2abd` est requalifié dans le commentaire : il reste dans Zot comme troisième digest du deb et
garde sa VSA à 0 ; c'est le cas de `17cc214b` qui s'inversera au rejeu de la 10. Script : sha256 `9e7b45f14975324f`.

**`signes/**`** : `releve-zot.sh` ne relève que `builds/`. Comme le 27/11, `signes/sample-app-deb` et `signes/depot-apt` n'y figurent que
sur une ligne `HORS`. La phrase de l'additif R7 (« R10 devra relever aussi les deux objets neufs ») promettait plus que le relevé de
la 20 ne lit. Les deux objets et leurs attestations de lien ont été lus en R7 (`signes-go-4-attester.log`, `signes-go-4-verifier.log`).
R10 ne les relit pas.

| Id | Mesure | Attendu | Confiance |
|---|---|---|---|
| R1 | `releve-dates.py ecrire` | « écrit : 5 clés, 34 pins » ; sha256 `c7511f1450b1e9a3…` ; `git diff --numstat` : `2 0` ; 2 lignes `non-epingle` (`b8ff5ebb`, `da76d95b`) | Haute (calcul à sec) |
| R2 | `releve-dates.py verifier`, après le commit du relevé | « relevé identique à git : 0 ligne(s) différente(s) », code 0 | Haute |
| R3 | `essai-rejeu.sh` (`SUFFIXE=-5`, script inchangé `ec6ece149147980f`) | 12 cas, 0 écart | Haute |
| R4 | `kpi-pose.sh sec` (journal `e17-sec.log`) | tenu ; 12 fichiers à poser ; aucune clé privée ; les 11 empreintes autres que `dates-git.tsv` égales à celles d'[`e16-sec.log`](e16-sec.log) ; `dates-git.tsv` : `c7511f1450b1e9a3` au lieu de `3a4d81b699849d84` | Haute (diff vide) |
| R5 | `releve-zot.sh` (`SUFFIXE=-4`, script `9e7b45f14975324f`) | **21 cas, 0 écart**, dont les 4 neufs de `17cc214b` et les 4 de `734e2abd` inchangés. Dans la synthèse, `DATES|builds/vex/sample-app-deb` compte 3 referrers, et la plus récente date est celle du VEX `5639b111` (30/11, vers 20:26Z) | Haute pour le bilan ; moyenne pour la synthèse (date annotée non relue avant) |

**Effet attendu de la pose** (R6, accord nommé, plus tard) : sur la VM, seul `/etc/kpi/dates-git.tsv` change de contenu. Les autres
fichiers sont réinstallés à l'identique, les unités rechargées, `kpi.service` relancé une fois. Lu ensuite par l'auditeur dans Grafana
(R7, `e17-grafana.log`, même script qu'avant la pose, avec une attente d'au plus 600 s) :
- `kpi_pins_non_releves` de `17cc214b` passe de 2 à 0, et la somme de 2 à 0 ;
- `kpi_pin_timestamp_seconds` apparaît pour `17cc214b` avec `8ca3739a22dc` = 1795792206 et `d4b7f14ce56b` = 1795789760 ;
- `ed471138e467` reste à 1795727441 pour `60f25f5c` ; `b8ff5ebb` et `da76d95b` restent non épinglés.

**Réserves écrites d'avant** :
- **VEX `575fe339` de `734e2abd`.** Il reste dans Zot jusqu'au 2026-12-27T09:36:37Z, et le scan de `734e2abd` n'est plus renouvelé.
  Le précédent est `60f25f5c` : il garde son VEX et son dernier scan, du 2026-11-26T11:17:12Z (`kpi_scan_timestamp_seconds` lu dans
  Grafana à 20:49:47Z), sans action. Le retirer ou le renouveler serait un
  choix du propriétaire, pas un pas de R10.
- **Réserve `ed471138` (e16)** : inchangée.

## Résultats R1 à R5 (note de 2026-11-30T21:00:12Z)

| Id | Journal | Mesuré |
|---|---|---|
| R1 | (hors journal, 20:54:15Z) | conforme : « écrit : 5 clés, 34 pins », sha256 `c7511f1450b1e9a3…`, `git diff --numstat` `2 0`, 2 lignes `non-epingle` (`b8ff5ebb`, `da76d95b`) ; relevé commité en `583fe414` |
| R2 | (hors journal, 20:54:44Z) | conforme : « relevé identique à git : 0 ligne(s) différente(s) », code 0 |
| R3 | [e7-essai-rejeu-5.log](e7-essai-rejeu-5.log) | conforme : 12 cas, 0 écart (dépôt `583fe414`, script `ec6ece149147980f`) |
| R4 | [e17-sec.log](e17-sec.log) | conforme : tenu, 12 fichiers, aucune clé privée ; seule l'empreinte de `dates-git.tsv` diffère d'`e16-sec.log` (`3a4d81b6…` → `c7511f14…`) |
| R5 | [e1-releve-zot-4.log](e1-releve-zot-4.log) | conforme : **21 cas, 0 écart** (dépôt `583fe414`, script `9e7b45f14975324f`). `DATES\|builds/vex/sample-app-deb` : 3 referrers, le plus récent à 2026-11-30T20:26:50Z (VEX `5639b111`). `17cc214b` : manifeste 200, `sig 1`, `att 6` (6 provenances SLSA v1 qui le nomment), 2 scans (20:10:56Z, 20:33:02Z), 1 VEX |

**5 mesures sur 5 conformes.** La pose sur sc-stockage (R6, sudo et ssh) et la lecture dans Grafana (R7) attendent l'accord nommé du
propriétaire.

## Pose et lecture dans Grafana (note de 2026-11-30T21:05:13Z)

**Accord nommé du propriétaire**, verbatim, à 2026-11-30T21:03:44Z : « J'autorise la pose ». La question était : « Autorises-tu la
pose e17 sur sc-stockage (sudo et ssh), puis la lecture dans Grafana ? ».

- **R6** : [e17-pose.log](e17-pose.log), `kpi-pose.sh pose` de 21:03:56Z à 21:04:20Z, dépôt `3ee95eda`. **Tenu** : 18 contrôles OK,
  0 KO, les mêmes qu'en e16. Exportateur et lecteur installés à l'identique (`fc0b8e0d…`, `2a378718…`) ; premier passage `success`
  pour les deux unités ; timer actif ; filtre réseau en place ; « pins sans date, journal illisible : 0 présentes ». Dans le fichier
  écrit sur la VM, `kpi_pins_non_releves` vaut 0 pour les 6 sujets, et `17cc214b` porte `d4b7f14ce56b` = 1795789760 et
  `8ca3739a22dc` = 1795792206 (`retire="0"`).
- **R7** : [e17-grafana.log](e17-grafana.log), lecture par l'auditeur, lue à 21:04:48Z. **Conforme à la prédiction** :
  - `kpi_pins_non_releves` de `17cc214b` vaut 0 (2 avant), et la somme vaut 0 ;
  - `kpi_pin_timestamp_seconds` de `17cc214b` : `d4b7f14ce56b` = 1795789760, `8ca3739a22dc` = 1795792206 ;
  - `ed471138e467` reste à 1795727441 pour `60f25f5c` ; `b8ff5ebb` et `da76d95b` restent non épinglés.

**7 mesures sur 7 conformes.** Le panneau 3 n'a pas été regardé, ni avant ni après : seule sa requête a été lue, et elle vaut 0.
