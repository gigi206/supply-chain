# Rejeu de zéro « go-amont », branchement du script frère dans `rejeu.sh` : banc à sec, prédictions (2026-12-01T14:00:28Z)

Ce banc éprouve le branchement de `07d-deb-go126/rejeu-bloc.sh` dans `rejeu.sh` (suite du 2026-12-01 de son en-tête), sans
jamais exécuter `rejeu.sh` depuis le dépôt. Une copie tourne dans `~/.cache/supply-chain-poc/rejeu-go-amont/branchement-banc`,
sous un environnement vide (`env -i`), avec `HOME` déplacé dans ce dossier. Un `mise` factice, placé en tête de `PATH`, inscrit
chaque appel avec ses arguments, `TAG`, `RESULTATS`, `ACCORD` et `DISTRO`, sans rien lancer. Les deux scripts que `rejeu.sh`
appelle sans `mise` (`rejeu-entrees.sh` et `vex-openbao.sh`) sont aussi remplacés par des factices. Ni cluster, ni Zot, ni VM,
ni ssh, aucun téléchargement. Le dossier est effacé à la fin.

Script : [rejeu-go-amont-branchement-banc.sh](rejeu-go-amont-branchement-banc.sh). Journal :
`rejeu-go-amont-branchement-banc.log`, jamais réécrit.

## Ce que le branchement change

- **Avant le démontage, sous RKE2 et Cilium.** `TAG_07D` et `ACCORD` sont exigés ; sans eux, `rejeu.sh` refuse avant
  `rejeu-entrees.sh garder`. `TAG_07D` hors de RKE2 et Cilium est refusé, comme `TAG_05`. `rejeu-bloc.sh entree` est appelée
  hors de `etape`, après `garder` (G2) ; un échec arrête le rejeu avant le démontage.
- **Bloc 06.** S1 amorce et les entrées de l'hôte sont gardées. Restent ensuite `s4b.sh taches_sources sources` (B3),
  `s4a.sh reseau` et `s4d.sh reseau` (B6), puis les 19 étapes du script frère dans l'ordre de sa liste `E`. Sous
  `POUSSER_VSA=1` seulement : `pousser_vsa`, `lire_vsa` et `porte`. `entrees-scan.sh pose` reste entre `scan_fraicheur` et
  `scan_grafana`. S4c, S4d prealables, S4d3, S6a et S6b sortent du rejeu.
- **Journaux.** `RESULTATS` est posé par appel, jamais exporté :
  - B3 et B6 écrivent dans le dossier du TAG du script frère (`07d-deb-go126/resultats/rejeu-bloc-<TAG_07D>`). Avis du
    conseiller : `06/resultats` réécrirait quatre journaux commités d'une brique close, et un dossier indexé par le libellé
    serait réécrit par une reprise sous le même libellé ;
  - les 9 appels de M5b, `entree` comprise, écrivent dans `05-rpm-mock/resultats`, là où ses gardes cherchent.
- **Mesure complète de `RJ`.** Elle couvre tous les scripts que le rejeu appelle encore, y compris ceux des tâches `mise` :
  `03/prefetch.sh` et `10/replay.sh` ont leur propre `lancer` ; 01, 19, 19b, 08b, 08c, 07a et `06/s1.sh` chargent
  `commun.sh` avec `here` sur leur brique ; `s6a.sh`, `s6b.sh`, `rejeu-entrees.sh`, `entrees-scan.sh`, `vex-openbao.sh` et
  `kpi-pose.sh` ne le chargent pas. Le défaut ne touche que M5b et `s4a.sh` à `s4d3.sh`. `fuites.sh` ne lit que les
  journaux des VM.
- **Reprise par `DEPUIS=`** (écrite dans l'en-tête). Elle demande un `TAG_07D` neuf, et `entree` est rejouée avant le démontage.
  `scan_grafana` relit les journaux de `scan_periodique` et `scan_fraicheur` du même TAG. `fermeture` et `deb` refusent
  des PipelineRuns existants (`builder` purge les siens).

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| Z (3) | entrées | copie égale au dépôt, dépôt égal à HEAD ; shellcheck : 0 ligne ; liste `E` : 20 étapes |
| N (12) | nominal (`POUSSER_VSA=1`, `TAG_05`, `TAG_07D`, `ACCORD`) | code 0 ; étapes du script frère = `E` ; 20/20 avec `TAG`, `ACCORD`, `DISTRO` ; `garder` < `entree` < démontage ; `entree` de M5b avant le démontage, avec le `RESULTATS` de la 05 ; 9/9 appels de M5b avec ce `RESULTATS` ; les 3 appels de B3 et B6 avec le dossier du TAG ; 0 appel de `s4c.sh`, `s4d3.sh`, `s6a.sh` ou `s6b.sh` ; 12 appels avec `RESULTATS` ; `entrees-scan` entre `scan_fraicheur` et `scan_grafana` ; suite `s4b`, `sources`, `s4a`, `s4d`, `reseau` ; fin atteinte, aucun message de S6 de la 06 |
| S (4) | sans `POUSSER_VSA` ni `TAG_05` | code 0 ; `E` sans les trois dernières étapes ; message des étapes sautées ; 0 appel de M5b |
| T (3) | sans `TAG_07D` | code 1 ; 0 appel ; message `KO   TAG_07D absent` |
| A (3) | sans `ACCORD` | code 1 ; 0 appel ; message `KO   ACCORD absent` |
| K (6) | k3s | avec `TAG_07D` : code 1, 0 appel, message ; sans : code 0, 0 appel du script frère, 0 de `rejeu-entrees.sh` |
| E (3) | `entree` du bloc 07d en échec | code 1 ; démontage non appelé ; message |
| D (4) | `DEPUIS=07d (scan_periodique)` | code 0 ; `entree scan_periodique scan_fraicheur scan_grafana pousser_vsa lire_vsa porte` ; démontage non appelé ; `entrees-scan` appelée une fois |

Bilan prédit : 38 OK, 0 KO. Durée : moins d'une minute.

## Critère

- 38 OK : le branchement appelle ce qu'il doit, dans l'ordre, avec les bonnes variables, et refuse avant le démontage. Suite :
  prédictions du rejeu entier.
- Un KO sur N2, S2 ou D2 (ordre), N3 à N9 (variables, étapes retirées) ou T, A, K, E (refus) : défaut du branchement, à
  corriger, puis nouveau passage avec un nouveau journal.
- Un KO sur Z ou sur la forme d'une mesure : défaut du banc, consigné tel quel, puis nouveau passage.

Non couvert : le contenu des étapes (bancs B3 à B14 et banc du script frère), un `RESULTATS` exporté par le lanceur (que
`rejeu.sh` ne retire pas), l'exécution réelle par `mise exec`.

## Résultat (note de 2026-12-01T14:01:29Z)

Passage 1 lancé à 14:01:03Z sur le dépôt `c9feddff`. Journal : [rejeu-go-amont-branchement-banc.log](rejeu-go-amont-branchement-banc.log).
Bilan : 38 OK, 0 KO, sortie 0, comme prédit. Le dossier du banc est effacé.

- N : 101 appels. L'ordre est `m5b-rejeu.sh entree`, `garder`, `rejeu-bloc.sh entree`, puis le démontage. Les 20 étapes du
  script frère sont appelées dans l'ordre de `E`, toutes avec `TAG=t7`, `ACCORD` et `DISTRO=rke2`. `RESULTATS` n'est posé
  que sur les 3 appels de B3 et B6 (dossier du TAG) et sur les 9 appels de M5b (`05-rpm-mock/resultats`). Aucun appel de
  `s4c.sh`, `s4d3.sh`, `s6a.sh` ni `s6b.sh`.
- T, A et K : sans `TAG_07D`, sans `ACCORD`, ou avec `TAG_07D` sous k3s, le refus tombe avant tout appel. E : un échec de
  `entree` arrête avant le démontage (2 appels : `garder` et `entree`).
- D : la reprise à `07d (scan_periodique)` rejoue `entree` avant le démontage, saute le démontage et reprend dans l'ordre.

Verdict : **branchement tenu à sec.** `rejeu.sh` n'a jamais été exécuté depuis le dépôt. Suite : prédictions du rejeu entier.
