# Prédictions : cible du scan du deb (CronJob, fraicheur-scan, entrees-scan), étape 7 de la 07d

Écrites le 2026-11-26T22:39:47Z (`date -u`), avant tout lancement de [`scan-go.sh`](../scan-go.sh). Script et prédictions commités ensemble.

Relevé qui précède (kubectl en lecture, 2026-11-26) : CronJob `scan/scan-sample-app-deb`, calendrier `15 11 * * *`, non suspendu ;
`IMAGE` des conteneurs d'init `analyser`, `attester` et `publier` sur `60f25f5c` (les deux autres n'ont pas d'`IMAGE`).

## sec (lecture ; dry-run serveur ; Zot en anonyme ; ni ssh ni écriture)

- C0 cible en place : `60f25f5c,60f25f5c,60f25f5c`.
- C1 rendu : 0 ligne d'écart hors `IMAGE` ; `IMAGE` rendues `734e2abd` ×3 ; autres variables inchangées.
- C2 `kubectl replace --dry-run=server` : code 0.
- C3 Zot : 0 referrer de scan pour `734e2abd` ; dernier scan de `60f25f5c` : non prédit (passage planifié de 11:15) ; aucun
  manifeste de `builds/vex/sample-app-deb` ne réfère `734e2abd`.

## cible (CLUSTER, ACCORD NOMMÉ : CronJob remplacé, pod du scanner)

- C4 cible après : `734e2abd` ×3.
- C5 Job réussi ; ligne `VEX|0 énoncé(s) vérifié(s), 0 retenu(s), 0 rejeté(s)|…/builds/vex/sample-app-deb|cosign code 1` (aucun
  VEX pour ce digest ; message de cosign non prédit).
- C6 `SCAN|…/builds/sample-app-deb@sha256:734e2abd…, 5 vulnérabilités, 0 KEV, 0 écartée(s) par un VEX` ; une ligne `PUBLIE|`
  referrer de `734e2abd`. Fondement : scan de l'hôte de l'étape 6 (`deb-go-scan.log` : 5 entrées chi, 0 stdlib, base du
  2026-11-26T06:22:34Z) et composition du scan en cluster de `60f25f5c` (`deb-tri-2.log` de la 07a : 67 = 62 stdlib + 5 chi).
  Si la base du scanner a changé depuis, le nombre peut changer : un écart sera relevé, pas corrigé.
- C7 un referrer de scan de `734e2abd` dans Zot (anonyme).

## fraicheur (VM sc-stockage, ACCORD NOMMÉ : ssh, sudo, configuration)

- F0 un scan de `734e2abd` existe (cible faite).
- F1 drop-in en place égal à celui de la 07c (`43101977…`) ; `SCANS` de `fraicheur-scan` et d'`entrees-scan` :
  `sample-app@f5e6bcb0` et `sample-app-deb@60f25f5c`.
- F2 une ligne changée par le rendu (le digest du deb).
- F3 drop-in installé = rendu ; `SCANS` de `fraicheur-scan` : `f5e6bcb0` et `734e2abd` ; passage `success` ; timer `active`.
- F4 horodatage du deb dans `fraicheur-scan.prom` = dernier scan de `734e2abd`.

## entrees-scan (07a, `entrees-scan.sh pose` puis `verif` ; VM, même accord que fraicheur)

- E1 pose : deux artefacts dans `SCANS` ; script installé identique (`9a43286a…`) ; premier passage `success` ; timer `active`.
- E2 verif : séries du deb dans Prometheus = jq sur l'énoncé relu (`g=Medium 3`, `g=Unknown 2`, correctif 5, `vex_documents 0`,
  sans séries `vex g=`) ; 5 lignes du deb dans Loki pour ce scan ; séries de `sample-app` inchangées (celles du 24/11). Le nombre
  total de séries n'est pas prédit (il dépend des gravités présentes).
- Gravités Medium 3 et Unknown 2 : celles des mêmes 5 identifiants chi sur `sample-app` (07c), non lues pour le deb.

## Réserves écrites d'avance

- `kubectl replace` du CronJob ne laisse aucune trace dans Loki (pas d'audit de l'API) ; le Job du scanner, si.
- Le rejeu de zéro (`s6a.sh`, `rejeu.sh`) garde `60f25f5c` jusqu'à la clôture (décision « Variante dans la 07d ») : il ramènerait
  les trois cibles à `60f25f5c`.
- Entre la cible et la fraicheur, `fraicheur-scan` (timer) lit encore `60f25f5c` : l'âge du scan du deb peut monter dans Grafana
  pendant cet intervalle.
