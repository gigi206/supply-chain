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

## Résultats (note de 2026-11-27T10:07:19Z)

| Id | Journal | Mesuré |
|---|---|---|
| R1 | (hors journal, 10:04:58Z) | conforme : « écrit : 5 clés, 32 pins », sha256 `3a4d81b699849d84…`, `git diff --numstat` `6 1`, 2 lignes `non-epingle` (`b8ff5ebb`, `da76d95b`) ; relevé commité en `ee6e41de` |
| R2 | (hors journal, 10:05:15Z) | conforme : « relevé identique à git : 0 ligne(s) différente(s) », code 0 |
| R3 | [e7-essai-rejeu-4.log](e7-essai-rejeu-4.log) | conforme : 12 cas, 0 écart, dont « lignes retirées du relevé : 0 2 » et « sec_rejeu, arbre propre : code 0 » (passage de l'exportateur sur l'hôte, Zot en anonyme) |
| R4 | [e16-sec.log](e16-sec.log) | conforme : tenu, 12 fichiers, aucune clé privée ; seule l'empreinte de `dates-git.tsv` diffère de `e15-sec.log` (`282d33fb…` → `3a4d81b6…`) |

**4 mesures sur 4 conformes.** La pose sur sc-stockage attend l'accord nommé du propriétaire.

## Pose (note de 2026-11-27T10:14:23Z)

**Accord nommé du propriétaire**, verbatim, à 2026-11-27T10:13:06Z : « J'autorise la pose ».

- [e16-pose.log](e16-pose.log) : `kpi-pose.sh pose` de 10:13:12Z à 10:13:24Z, dépôt `8e849e65`, **tenu**. Tous les contrôles sont OK :
  - exportateur et lecteur installés à l'identique (`fc0b8e0d…`, `2a378718…`) ;
  - premier passage `success` pour les deux unités, timer actif, filtre réseau en place ;
  - « pins sans date, journal illisible : 0 présentes ».
  Dans le fichier écrit sur la VM, `kpi_pins_non_releves` vaut 0 pour les 5 sujets, et `ed471138` porte un
  `kpi_pin_timestamp_seconds` (`retire="0"`) de 1795727441.
- [e16-grafana.log](e16-grafana.log) : lecture par l'auditeur dans Grafana.
  - À 10:13:33Z, Prometheus montrait encore les anciennes valeurs : son passage de lecture n'avait pas encore eu lieu.
  - À 10:13:45Z, **conforme à la prédiction** :
    - `kpi_pins_non_releves` vaut 0 pour `734e2abd` (5 avant), et la somme vaut 0 (le panneau 3 a un seuil rouge à 1) ;
    - `kpi_pin_non_epingle` a disparu pour `ed471138`, remplacé par `kpi_pin_timestamp_seconds` = 1795727441 (réserve ci-dessus) ;
    - `b8ff5ebb` et `da76d95b` restent non épinglés.
