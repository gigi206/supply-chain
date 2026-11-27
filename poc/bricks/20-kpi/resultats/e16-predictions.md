# Brique 20 : relevé des dates réécrit pour le deb `734e2abd` (07d, étape 7), prédictions (2026-11-27T10:04:41Z)

**Choix du propriétaire**, verbatim, à 2026-11-27T10:03:25Z (horodatage du journal de session) : « Garder, avec réserve ». La question
était : « Que faire de la date tardive de ed471138 dans le relevé des dates ? ». La recommandation venait du conseiller. Ce choix
ne vaut pas accord de pose : la pose sur sc-stockage sera demandée à part, avec un accord nommé.

**Réserve datée.** La pipeline de l'ancien deb, `ed471138`, est en service depuis le 23/11 (`s4d.sh`, digest calculé à l'exécution).
Le relevé la date du 2026-11-26T21:10:41Z, premier commit qui l'écrit hors des fichiers exclus : `construction-go.sh` (8aad40de),
constante de comparaison `PIPE06`. La définition de `date_conf` (24/11) est appliquée telle quelle. Seule cette date est fausse : elle est
tardive d'environ trois jours. La réserve est consignée dans git, pas dans Grafana. Tout script qui citera un jour `b8ff5ebb` ou
`da76d95b` les datera de la même façon. À revoir à la clôture : corriger la définition rouvrirait la 20 et son banc.

| Id | Mesure | Attendu |
|---|---|---|
| R1 | `releve-dates.py ecrire` | « écrit : 5 clés, 32 pins » ; fichier identique au calcul à sec de 09:49Z (sha256 `3a4d81b699849d84…`) ; `git diff --numstat` : `6 1` (5 pins neufs ; ligne de `ed471138` changée) ; 2 lignes `non-epingle` (`b8ff5ebb`, `da76d95b`) |
| R2 | `releve-dates.py verifier`, après le commit du relevé | « relevé identique à git », code 0 |
| R3 | `essai-rejeu.sh` (`SUFFIXE=-4`, script `ec6ece149147980f`, seul changement : l. 30, attendu `0 2` au lieu de `0 3`) | 12 cas, 0 écart |
| R4 | `kpi-pose.sh sec` (journal `e16-sec.log`) | tenu ; 12 fichiers à poser ; les 11 empreintes autres que `dates-git.tsv` égales à celles de [`e15-sec.log`](e15-sec.log) (rien n'a changé depuis `faf63450` dans l'exportateur, les unités, les clés ni `kpi-pose.sh`) ; `dates-git.tsv` : `3a4d81b699849d84` au lieu de `282d33fb392c6663` |

**Effet attendu de la pose** (accord nommé, plus tard) : sur la VM, seul `/etc/kpi/dates-git.tsv` change de contenu. Les autres
fichiers sont réinstallés à l'identique, les unités rechargées, `kpi.service` relancé une fois. Lu ensuite par l'auditeur dans Grafana :
- `kpi_pins_non_releves` de `734e2abd` passe de 5 à 0 ;
- `kpi_pin_non_epingle` de `ed471138` disparaît, remplacé par un `kpi_pin_timestamp_seconds` daté de 1795727441 ;
- `b8ff5ebb` et `da76d95b` restent non épinglés.
