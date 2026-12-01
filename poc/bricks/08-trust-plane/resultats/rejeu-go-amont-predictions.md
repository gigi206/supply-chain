# Rejeu de zéro « go-amont » : prédictions du rejeu entier (écrites à 2026-12-01T14:23:21Z, avant tout lancement)

Rejeu de zéro sous l'option (b) du propriétaire (2026-12-01T07:36:09Z) : le bloc 06 réduit à B3 et B6, puis le script frère
`07d-deb-go126/rejeu-bloc.sh` (deb 1.0.0-4 `17cc214b`). Protocole : [rejeu-go-amont-protocole.md](rejeu-go-amont-protocole.md) ;
branchement tenu à sec : [rejeu-go-amont-branchement-predictions.md](rejeu-go-amont-branchement-predictions.md) (38 OK).
Modèle : [rejeu-un-trait-1-predictions.md](rejeu-un-trait-1-predictions.md), dernier rejeu entier (23/11).

**Rien n'est lancé.** Le lancement attend l'accord nommé du propriétaire (voir « Ce que couvre l'accord »).

## Commande (racine du dépôt)

```
DISTRO=rke2 POUSSER_VSA=1 TAG_05=m5b-5 TAG_07D=go-amont-1 ACCORD='<réponse du propriétaire, verbatim>' mise run confiance:rejeu -- go-amont-1
```

- Libellé `go-amont-1` : libre, relevé par `find` dans `08-trust-plane/resultats`, `10-independent-replay/resultats` et `20-kpi`
  (aucun fichier `*go-amont-1*`). Il sert aussi au suffixe Kyverno (`rejeu-go-amont-1`), au `JALON` de la 10
  (`rejeu-go-amont-1-r5`) et au `REJEU` de la 20.
- `TAG_05=m5b-5` : libre (journaux de M5b pris : `m5b-1` à `m5b-4`). `TAG_07D=go-amont-1` : libre (dossiers pris :
  `rejeu-bloc-banc-bloc-2`, `-3`, `-3-temoin`). `entree` de M5b et `entree` du script frère le revérifient avant le démontage.
- Journal : `rejeu-go-amont-1.log`, jamais réécrit (`tee` écraserait un journal de même libellé : un libellé neuf par tentative).

## Historique des pièces

Aucun rejeu entier n'a tourné depuis `un-trait-1-reprise` (2026-11-23T23:34:39Z). Chaque prédiction porte l'un de ces trois
historiques, qui fixe sa confiance :
- **rejoué le 23/11** : passé dans `un-trait-1` ou sa reprise, inchangé depuis ;
- **changé, jamais rejoué** : modifié depuis le 23/11 (07c, `e61a4da6` à `122168d9` : images d'essai, J2 à J6, Kyverno,
  cibles du scan et VSA de la 10 portées à `f5e6bcb0` ; D1 et D2 ; réglages Nix de la 19 et de la 19b ; `RESULTATS` par appel) ;
- **jamais lancé** : le bloc 07d (B3 à B14) et le bloc 20 dans un rejeu.

## Prédictions

| # | Étapes | Attendu (constantes du code à HEAD) | Historique | Confiance |
|---|---|---|---|---|
| P1 | gardes d'avant démontage | `m5b-rejeu.sh entree` sous `m5b-5` : copie relue, contrôles tenus ; `rejeu-entrees.sh garder` : 3 OK, « bilan : tenu » ; `rejeu-bloc.sh entree` sous `go-amont-1` : 38 OK, comme le passage réel par `mise exec` sous `banc-bloc-3` (hôte seul, 13:05:23Z) | M5b et `garder` rejoués le 23/11 ; `entree` lancée réellement le 01/12 sous un TAG de banc | haute |
| P2 | démontage à « J7 (réseau) » | toutes tenues ; « J6 » pose la ConfigMap `porte` depuis `taches.yml` sans `746c2e11` ni `3726ff0b` (D2) ; « J7 (construction) » reconstruit `sample-app@f5e6bcb0` (`APP_REF` de `construction.sh`) | changé, jamais rejoué : `f5e6bcb0` produit une fois dans le cluster par `construction.sh` (07c, `construction-construire.log`), D2 tenue à sec (12 OK) | moyenne |
| P3 | « J8 (tests) » à « J8 (contrôleurs) » | tenues ; dans « J8 (contrôleurs) », un watch refusé dans les 60 s qui suivent un démarrage de kube-apiserver est écarté (`CONSTAT`), sans KO | `secrets_ctrl_juge` tenue à la reprise du 23/11, jamais d'un seul trait | moyenne |
| P4 | 01, 19, 19b | tenues ; « 19b (L2) » pose `max_line_size: 960KB` ; « 19 (O3) » déploie l'alerte `LignesPerdues` | changé, jamais rejoué : réglages repris de la branche Nix (`f839b960`), tests `promtool` tenus par la session Nix | moyenne |
| P5 | 07a (G1 à G8), 07b (clé VEX, accès VEX) | `g2_image` redonne `b799feda…` ; clé VEX neuve : `vex-cle-publique.pem` réécrite, SPKI différente de `aeef0a8c…` ; G4 et le passage périodique portent sur `f5e6bcb0` | changé, jamais rejoué (cibles portées à `f5e6bcb0`) | moyenne |
| P6 | 10 (VSA), contrôles 6 et 7, G6 | VSA de `f5e6bcb0` re-poussée par le compte `poc-replay`, depuis l'hôte (sc-replay n'est pas sollicitée) : manifeste `f6442817…`, comme le 25/11 (`r5-pousser_vsa.log`), si `f5e6bcb0` est reconstruit à l'identique (P2) ; contrôles 6 et 7 : 0 écart ; G6 tenu | changé, jamais rejoué (`122168d9`) | moyenne |
| P7 | 08c, « J8 (résolveurs) », « 06 (S1, amorce) », « 06 (entrées de l'hôte) » | tenues comme le 23/11 ; `replacer` : 3 fichiers, `Packages` `4f2c68d6…`, « bilan : tenu » | rejoué le 23/11 | haute |
| P8 | B3 « 06 (S4b, sources) », « 07d (sources) » | fermeture des sources `50dc73f7…` dans Zot et dans `$W/s4b-06/sources-1.digest` ; journaux `s4b-*.log` dans `07d-deb-go126/resultats/rejeu-bloc-go-amont-1` | jamais lancé seul (limite du banc, voir plus bas) | moyenne |
| P9 | B6 « 06 (S4a, reseau) », « 06 (S4d, reseau) », « 07d (reseau) » | les 2 NetworkPolicy `builder-sans-sortie` et `construction-deb-sans-sortie` posées ; contrôle en lecture du script frère tenu ; journaux dans le dossier du TAG | jamais lancé seul (limite du banc) | moyenne |
| P10 | B5a à B5d, B4 | republication sans signature, `TZ=Europe/Paris` : tâches `4dac0609`, `588617b8`, `ee7e49ac`, `b4635986`, `fc29f221` ; pipelines `83169ee0`, `271dbb2f`, `8ca3739a` ; archive Go `2dfbca42`, deux poussées | banc B5 tenu dans un Zot jetable (91 OK) et banc du script frère ; jamais dans le vrai Zot | moyenne |
| P11 | B7 builder, B8 fermeture, B9 packaging, B10 deb | image `627a3614…` ; fermeture `e47f8719…` (deux PipelineRuns) ; artefact `d4b7f14c…` (deux poussées) ; deb `17cc214b…` (deux PipelineRuns, signés par Chains) | mesurés dans le cluster les 26 et 27/11 (07d), jamais en rejeu ; `prefetch-deb` lit snapshot.debian.org depuis le cluster | moyenne |
| P12 | B11 déclencheurs | variante de `s4d3.sh` sur la pipeline `8ca3739a` ; le rattrapage reconstruit `17cc214b` | jamais lancé dans le rejeu ; banc B11 (V1 corrigé) ; mesuré en R6 de la 07d | moyenne |
| P13 | B12 scan, `entrees-scan pose` | scan sans VEX de `17cc214b` : 5 vulnérabilités, 0 KEV (`scan-go-4-cible.log`) ; fraîcheur ; `grafana` tenu | jamais lancé dans le rejeu ; base Grype du jour | moyenne |
| P14 | B13 VSA, B14 porte (`POUSSER_VSA=1`) | VSA du deb re-poussée sans être refaite : manifeste `5bca79d7…`, relu en anonyme ; porte : deb `17cc214b` admis | jamais lancé dans le rejeu ; bancs B13 et B14 | moyenne |
| P15 | bloc 05 (M5b, `m5b-5`) | images `70f8c412…` et `6de899ac…`, artefact `333b7322…`, fermeture rpm `09838980…`, rpm `07b7bd6f…` ; journaux dans `05-rpm-mock/resultats` | rejoué le 23/11 (`m5b-4`) ; seul changement : `RESULTATS` par appel (banc du branchement) | haute |
| P16 | 08 (Kyverno corrigé) | `construire` et `image` : `eec37159…` ; `pose` : témoin officiel FAIL avec erreur interne, puis `horodate` PASS, `sans-provenance` FAIL, `hors-livraison` PASS ; bilan tenu | rejoué le 23/11 ; images d'essai portées à `f5e6bcb0` depuis (`e61a4da6`) | moyenne |
| P17 | 20 (compte, KPI pose) | compte `kpi-journal` créé (Viewer) ; `au_rejeu` : clés publiques réécrites comptées (au moins 2, scanner et VEX ; Chains et TSA non prédites), `releve-dates.py ecrire` réécrit `dates-git.tsv` (prévu par la procédure de la 20) ; 12 fichiers posés, timer actif, aucune signature refusée | jamais lancé dans un rejeu | basse |
| P18 | fuites, 08b (CIS) | aucun secret ; CIS : sc-confiance 80 PASS, 5 FAIL, 38 WARN ; sc-build 20 PASS, 61 FAIL, 42 WARN | rejoué le 23/11 | haute |

## Limite du banc du branchement et critère d'arrêt

Le banc ne couvre que l'aiguillage : l'ordre, les variables et les refus. Deux points ne reposent que sur des lectures :
- **B3 et B6 appelés seuls**, sans `s4b.sh prealables`, ni S4a, S4c ou S4d entières. Les lectures disent qu'ils n'en dépendent
  pas (additifs de 08:08:55Z et de 09:19:47Z). Un KO dans P8 ou P9 sera classé « défaut du branchement » : arrêt, correction à
  sec avec son banc, puis reprise.
- **L'exécution réelle par `mise exec`.** Elle n'est mesurée que pour `entree` (P1). Un KO dû à l'environnement (outil absent,
  variable perdue) avant la première étape de PipelineRun sera classé de la même façon.

**Critère d'arrêt** : `rejeu.sh` s'arrête seul au premier échec (`set -euo pipefail`), et le script frère au premier digest
différent de l'attendu. Aucune étape n'est relancée sans un nouveau libellé, un `TAG_05` et un `TAG_07D` neufs. Le journal en échec
reste tel quel.

**Reprise par zone** (`DEPUIS=<étape>`) :

| Zone | Reprise |
|---|---|
| avant le démontage | refus sans dégât ; corriger et relancer sous un nouveau libellé |
| démontage à « J8 (contrôleurs) » | reprise à l'étape en échec, tant que la 08c n'est pas appliquée |
| 08c et après | une reprise à une étape antérieure à la 08c casse (`rejeu.sh`, l. 40-43) : reprise à l'étape en échec, ou rejeu de zéro |
| bloc 07d | `entree` est rejouée avant tout, sous le nouveau `TAG_07D` ; reprise à « 07d (scan_periodique) » au plus tard pour `scan_grafana` ; « 07d (fermeture) » et « 07d (deb) » refusent leurs PipelineRuns existants : retrait sur accord d'abord |
| bloc 05 | `TAG_05` neuf, comme le 23/11 |
| Kyverno, 20, fuites, CIS | reprise à l'étape en échec |

## Durée (calcul, non garanti)

- `un-trait-1` : 20:35:05Z à 22:07:01Z, soit 5516 s jusqu'à l'arrêt dans « J8 (contrôleurs) », puis 4805 s pour la reprise ;
  au total 10321 s.
- Bloc 06 retiré : 2301 s (somme des durées de la reprise, « 06 (S1, amorce) » à « 06 (S6a, porte) »).
- Bloc 07d : de 2600 à 6200 s environ. Les deux PipelineRuns du deb ont pris 825 s (26/11) et 2731 s (27/11 ; un sbuild de
  2197 s) ; le rattrapage reconstruit le deb une fois de plus (810 s pour S4d3 de la 06). `fin_pr` attend 3600 s au plus,
  au-dessus du pire sbuild mesuré.
- Bloc 20 : non mesuré dans un rejeu.
- **Total : environ 3 h à 4 h.**

**Fenêtres.** « 07d (scan_periodique) » attend 13:00 UTC si elle tombe entre 09:00 et 12:59 UTC : c'est un retard, pas un
échec. Lancé le 01/12 avant 23:00 UTC, le rejeu atteint cette étape avant 09:00 UTC le 02/12, même au pire du calcul.
« 07a (passage périodique) » ne refuse aucune heure (le 09:00 de `plateforme.sh` l. 1534 est un commentaire ; les refus des
l. 1689 et 1712 sont dans `g8_suspendre` et `g8_reprendre`, hors du rejeu).

## Ce que couvre l'accord (à nommer au lancement)

- Destruction et recréation de sc-confiance, sc-build et sc-stockage (`vm.sh`, `qemu:///system`, sans sudo). sc-replay n'est
  pas touchée (`VMS` de `vm.sh`).
- Pods, Jobs, CronJobs, timers et PipelineRuns dans le cluster neuf.
- Écritures dans le Zot neuf, dont les deux poussées de VSA (`POUSSER_VSA=1` : VSA de la 10 et VSA du deb).
- Signatures :
  - pipeline des sources, re-signée à chaque passage (B3) ;
  - « 05 (signature) » de M5b, par précaution : sans `SIGNER`, elle reprend les signatures versionnées dans git (lu, non
    mesuré) ;
  - clés neuves de Chains, du scanner, de la TSA et du VEX, et ce qu'elles signent dans le cluster.
- Requêtes externes : images et binaires épinglés, snapshot.debian.org (prefetch), base Grype.
- `ACCORD` recopie la réponse du propriétaire dans les journaux du script frère.
- **Reprises par `DEPUIS=`** : couvertes ou non par cet accord, à préciser. Sinon, un arrêt laisse le cluster démonté jusqu'à
  la réponse.

## Conséquences attendues

- Les clés de la plateforme sont neuves (Chains, scanner, TSA, VEX) : clés publiques à relire et à commiter.
- Perdus avec les VM (accepté pour la démo) : historiques de Loki et de Grafana, VEX signés (dont `5639b111` du deb), clé
  Transit `lien`, signatures OpenPGP et attestations de lien de la 09 (rien ne les recrée dans le rejeu), export Hubble
  (absent de `rejeu.sh`).
- Pour les autres sessions, non relevé dans le cluster :
  - clés `nix-transit/` d'OpenBao et image `nix/traefik@aaebc3ab…` dans Zot (session Nix, recréation à sa charge) ;
  - ce que la session argo-l3 a posé dans le cluster ou dans Zot.

## Après le rejeu

Accords nommés, comme prévu au protocole : clés publiques commitées, `releve-dates.py ecrire`, pose des KPI, VEX re-signés,
`releve-zot.sh` réécrit. La 09 (intégrée au rejeu ou refaite à la main) reste au choix du propriétaire.

## Résultat

À écrire après la fin, sous ce titre, sans réécrire les prédictions.

*Renvoi* : le résultat est écrit plus bas, dans les notes datées des passages et sous « Résultat du rejeu entier ».

## Correction des prédictions (note de 2026-12-01T14:29:30Z), sur avis du conseiller

Trois vérifications de l'écriture n'avaient pas vu ce qu'elles cherchaient (sortie tronquée, littéral au lieu de variable,
historique tiré du seul `git log` de `rejeu.sh`). Refaites en lecture, sans rien lancer.

**1. Entrées qui donnent `f5e6bcb0` (P2).** `git grep` sans troncature sur les scripts appelés par le rejeu :
- J2 (`stockage.sh registre`) pousse `f5e6bcb0` depuis `APP_LAYOUT=~/.cache/supply-chain-poc/w/b04-1.26.11/app-layout`,
  hors de `$W` (`$W` = `~/.cache/supply-chain-poc/08/travail`, le dossier de l'hôte que `vm.sh detruire` efface). Présent, index
  `sha256:f5e6bcb0e0fb…`.
- « J7 (voie D) » lit la toolchain dans `$POC_OUTILS/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64`, hors de
  `$W` : présente. Elle interroge sum.golang.org (requête externe, couverte par l'accord).
- « J7 (construction) » lit `~/.cache/supply-chain-poc/03/f2/fermeture-1.digest` et `w/b03` : présents.
- J4 (`tekton.sh` l. 233 et 284) et « J7 (construction) » (`construction.sh` l. 99) poussent leurs images d'essai depuis le même
  layout. Ce sont, avec J2, les seuls lecteurs du layout parmi les scripts de la 08 et `plateforme.sh` (`git grep` de
  `b04-1.26.11` et `APP_LAYOUT`). J5, J6, J8, Kyverno et 07a citent le digest comme attendu (`APP_DIGEST`, `IMAGE`).
- `07c/reference-layout.sh` et `go-domaine.sh` ne sont pas appelés par `rejeu.sh`.

**2. sc-replay (P6, P14).** `etape_pousser_vsa` de `replay.sh`, lue en entier, et le code de tête (hors fonctions) ne
contiennent ni `$VM`, ni `$VM_IP`, ni `ssh`, ni `virsh` : seules les fonctions `v` et `sur` les portent, et l'étape ne les
appelle pas. Les fonctions que le script frère extrait de `rejeu-go-4.sh` (`vider`, `hors_zot`, `connexions`, `anon`,
`etape_pousser_vsa`, `etape_lire_vsa`) non plus. Les deux poussées lisent la copie `10/ca-poc.crt` de la CA du PoC : J2 garde
la CA tant que sa clé existe (`stockage.sh` l. 48, clé sous `08/secrets`, hors de `$W`) ; copie égale à `08/pki/ca-poc.crt`.
sc-replay, arrêtée depuis le 30/11, n'est donc pas sollicitée.

**3. Historique des pièces.** `git diff --stat 422203b6 HEAD` (commit en place au lancement de `un-trait-1-reprise`,
22:14:30Z le 23/11), hors `resultats/` et hors des briques que le rejeu n'appelle pas : 94 fichiers. Reclassement :
- **P3** : `preuves.sh` changé (07c : `APP_DIGEST`, l. 6, 72, 134 et 2182) → changé, jamais rejoué. Confiance moyenne,
  inchangée.
- **P4** : en plus des réglages Nix, `journalisation.sh` (`installer`) copie les tableaux de la 20 et de la 07b
  (`kpi-supply-chain.json`, `vulnerabilites-vex.json`), et `liste-proxy.sh` est neuf. Confiance moyenne, inchangée.
- **P7** : `08c-durcissement`, `06-deb-sbuild/s1.sh` et `rejeu-entrees.sh` sont inchangés. `commun.sh` a changé (`RJ` figé,
  `617d8429`) sans effet sur ces étapes : `here` y est sur leur brique. Il reste rejoué le 23/11, confiance haute.
- **P15** : `05-rpm-mock` inchangé ; `commun.sh` (`RJ`) corrigé par `RESULTATS` sur chaque appel (banc du branchement).
  Confiance haute, inchangée.
- **P18** : `fuites.sh` changé (`b0bbec5f` et `860d15e2`, 24 et 25/11 : mot de passe de `kpi-journal`, secrets des 07a, 09
  et 10) → changé, jamais rejoué. **Confiance abaissée à moyenne.** CIS (08b) inchangé.

**Commande.** `ACCORD='…'` casserait sur une apostrophe (« J'autorise »). La commande passe à des guillemets doubles :

```
DISTRO=rke2 POUSSER_VSA=1 TAG_05=m5b-5 TAG_07D=go-amont-1 ACCORD="<réponse du propriétaire, verbatim>" mise run confiance:rejeu -- go-amont-1
```

La ligne recopiée dans `rejeu-bloc-go-amont-1/entree.log` sera relue avant la suite.

## Accord de lancement (note de 2026-12-01T14:38:16Z)

Accord du propriétaire, verbatim, à 2026-12-01T14:38:02Z (journal de la session) : « Lance, reprises comprises », en réponse à « Je lance le rejeu de zéro « go-amont-1 » ? ». Il couvre ce qu'énumère « Ce que couvre l'accord » et les reprises par `DEPUIS=` à l'étape en échec, sous un libellé, un `TAG_05` et un `TAG_07D` neufs, sans nouveau démontage ni retrait de PipelineRuns. Recopié tel quel dans `ACCORD`.

## Résultat du passage `go-amont-1` : arrêt à « 19b (L4) » (note de 2026-12-01T16:10:25Z)

Journal : [rejeu-go-amont-1.log](rejeu-go-amont-1.log), jamais réécrit. Lancé à 14:38:29Z, **arrêt à 16:08:34Z, code 1**,
dans « 19b (L4) », étape `secrets` de `journalisation.sh` : `KO   page d'export : HTTP 400 ()`, trois essais. 36 étapes passées
avant l'arrêt (5240 s cumulées), sans aucun autre `KO`.

| # | Résultat |
|---|---|
| P1 | **tenue** : `entree` de M5b sous `m5b-5` (5 fichiers signés), `garder` (« bilan : tenu »), `entree` du script frère sous `go-amont-1` (8 fichiers signés, 0 référence citée avant d'être produite, accord recopié tel quel) ; démontage en 4 s |
| P2 | **tenue** : J2 à J7 passées ; « J7 (construction) » : `sample-app@f5e6bcb0…` reconstruite dans le PipelineRun `j7-sample-app`, signée par Chains |
| P3 | **tenue** : « J8 (tests) » à « J8 (contrôleurs) » passées, « J8 (contrôleurs) » en 20 s, sans `KO` (première fois d'un seul trait) |
| P4 | **non tenue** : 01, 19, « 19b (L2) » à « 19b (L6, contrôle) » passées ; arrêt dans « 19b (L4) », `temoins` passé (J1 à J8 lus par l'auditeur dans Grafana), `secrets` en échec |
| P5 à P18 | non atteintes |

**Cause, lue dans le code** (aucune requête à Loki) : `etape_secrets` exporte tout Loki depuis une date fixe, le début du
schéma (`2026-11-01T00:00:00Z`, `journalisation.sh` l. 557), jusqu'à maintenant. À 16:08:34Z le 01/12, la fenêtre fait
2 650 114 s (736 h). `loki.yaml` ne règle pas `max_query_length`, dont le défaut est de 721 h : Loki refuse la requête (400).
Le 23/11, la fenêtre faisait 22 jours. C'est une **bombe de calendrier du contrôle**, pas un défaut du rejeu, des droits ni de
la journalisation. Seul `journalisation.sh` porte cette date fixe (l. 557 et 581, `git grep`) ; l'exportateur des KPI
interroge Loki sur 720 h.

**Correction** (`journalisation.sh`) : une fonction `fenetre_export` rend `max(début du schéma, maintenant - 720 h)`.
720 h est la `retention_period` de `loki.yaml` : la rétention efface les lignes plus anciennes. Le compte de contrôle
(`count_over_time`, l. 581) prend la même fenêtre. La fenêtre est écrite dans le journal. Rien d'autre ne change.

**Banc hors ligne, prédiction** ([rejeu-go-amont-l4-banc.sh](rejeu-go-amont-l4-banc.sh), journal
`rejeu-go-amont-l4-banc.log`) : A1 à A3 (syntaxe, fonction unique, plus de date fixe hors d'elle), B1 à B3 (23/11 22:00Z et
01/12 00:00Z : début du schéma ; 01/12 16:08:34Z : `2026-11-01T16:08:34Z`), C1 à C3 (fenêtre corrigée de 720 h, ancienne de
2 650 114 s, 720 h dans six mois). **Bilan prédit : 9 OK, 0 KO.**

**Reprise, prédiction** (accord « Lance, reprises comprises ») :

```
DISTRO=rke2 POUSSER_VSA=1 TAG_05=m5b-6 TAG_07D=go-amont-2 ACCORD="Lance, reprises comprises" DEPUIS='19b (L4)' mise run confiance:rejeu -- go-amont-1-reprise
```

- Libellé `go-amont-1-reprise`, `TAG_05=m5b-6` et `TAG_07D=go-amont-2` libres (relevé par `ls`). La 08c n'est pas encore
  appliquée : la reprise à « 19b (L4) » est permise (`rejeu.sh` l. 40-43).
- R0 : les trois gardes rejouées avant le démontage, tenues comme P1 ; démontage à « 19b (L6, contrôle) » « sautées ».
- R1 : « 19b (L4) » tenue : `temoins` comme au passage 1, `secrets` avec une fenêtre de 720 h au plus (depuis le début des
  lignes du cluster neuf, toutes d'aujourd'hui), « export complet » et 0 ligne pour chaque motif, témoin positif retrouvé.
- Puis P5 à P18, inchangées. Durée : de l'ordre de 2 h à 3 h (calcul : total prévu moins les 5240 s passées).
- **Réserve** : ce n'est plus un rejeu d'un seul trait ; le démontage et les étapes jusqu'à « 19b (L6, contrôle) » viennent
  du passage `go-amont-1`.

*Note de 2026-12-01T16:10:51Z* : banc lancé à 16:10:44Z sur `176026b9` ([journal](rejeu-go-amont-l4-banc.log)) : **9 OK, 0 KO, code 0, comme prédit.** Suite : reprise selon la commande ci-dessus.

## Résultat de la reprise `go-amont-1-reprise` : arrêt à « 19b (L4) » (note de 2026-12-01T17:43:19Z)

Journal : [rejeu-go-amont-1-reprise.log](rejeu-go-amont-1-reprise.log), jamais réécrit. Lancée à 16:11:00Z sur `63b6e015`,
**arrêt à 16:16:58Z, code 1**, dans « 19b (L4) », étape `secrets` de `journalisation.sh`.

| # | Résultat |
|---|---|
| R0 | **tenue** : `entree` de M5b sous `m5b-6` (5 fichiers signés), `garder` (« bilan : tenu »), `entree` du script frère sous `go-amont-2` (8 fichiers signés, 0 référence citée avant d'être produite, accord recopié tel quel) ; étapes jusqu'à « 19b (L6, contrôle) » sautées |
| R1 | **non tenue** : `temoins` passé (J1 à J8 lus par l'auditeur dans Grafana en 2 à 4 s) ; `secrets` : fenêtre d'export `2026-11-01T16:13:36Z à 2026-12-01T16:13:36Z` (720 h, plus de HTTP 400 : la correction tient en réel), pages passées en 200 jusqu'à la page qui commence à `1796141083744337759` (16:04:43Z), puis trois échecs identiques : `HTTP 000 (curl: (56) OpenSSL SSL_read: OpenSSL/4.1.0: error:1C800064:Provider routines::bad decrypt` |
| P5 à P18 | non atteintes |

Aucune copie laissée par le passage en échec : `secrets-l4`, `lki.out`, `lki.err` et `refus.out` absents de `08/travail` (`ls`).

**Cause probable, à mesurer avant toute correction.** Même erreur archivée le 02/11 (README de la 19b, l. 304 ;
`l4-secrets-deuxieme-passage.log`) : pages de 5 000 lignes, Loki journalisait « ResourceExhausted » sur un message gRPC
interne de plus de 4 Mo, et curl échouait sur « bad decrypt ». Corrigé alors par des pages de 1 000 lignes. Changement depuis le
23/11 sur ce chemin : `max_line_size` porté à 960KB (`f839b960`), donc une page de 1 000 lignes peut de nouveau dépasser 4 Mo.
La pile de l'hôte (curl 8.23.0 et OpenSSL 4.1.0 de linuxbrew, installés les 15 et 27/10) n'a pas changé depuis le 23/11.

**Mesures prévues** (lecture seule vers Loki depuis l'hôte, aucun ssh ; corps des réponses sous `08/travail` en 0700, jamais
affichés, effacés) : même requête, même `start` et même `end`, avec `limit` à 1000, 100, 10 et 1 (code, octets, durée) ;
la même avec `/usr/bin/curl` (OpenSSL 3.5.5) à `limit=1000` ; longueur maximale des lignes des pages qui passent (`jq`,
jamais le contenu).

*Note de 2026-12-01T17:44:23Z* : mesure écrite ([rejeu-go-amont-l4-mesure.sh](rejeu-go-amont-l4-mesure.sh), journal
`rejeu-go-amont-l4-mesure.log`), lecture seule vers Loki depuis l'hôte, aucun ssh. **Prédiction** :
- curl de linuxbrew, `limit=1000` : HTTP 000, « bad decrypt », comme la reprise ; `limit=100`, `10` et `1` : HTTP 200 ;
- `/usr/bin/curl` (OpenSSL 3.5.5), `limit=1000` : échec aussi (code 000 ou erreur plus claire), `limit=100` : HTTP 200 ;
- les pages qui passent montrent au moins une ligne bien plus longue que la moyenne (centaines de Ko) ;
- journal de Loki : au moins une ligne « ResourceExhausted » entre 16:13:00Z et 16:17:30Z, et pendant la mesure.

Si `limit=1000` passe avec les deux curl, la cause n'est pas la taille : pas de correction par `limit`, retour au conseiller.

*Note de 2026-12-01T17:47:09Z* : mesure lancée à 17:44:31Z sur `b6907ad0` ([journal](rejeu-go-amont-l4-mesure.log)), code 0, aucune copie
restante (`mesure-l4` et `lki.out` absents).
- **Tenu** : curl de linuxbrew, `limit=1000` : HTTP 000 après 60,0 s, « bad decrypt » ; `limit=100`, `10`, `1` : HTTP 200 en
  0,03 s. `/usr/bin/curl` : `limit=1000` : HTTP 000 après 60,0 s (« decryption failed or bad record mac », OpenSSL 3.5.5) ;
  `limit=100` : HTTP 200. La pile TLS de l'hôte n'est pas en cause.
- **Tenu** : journal de Loki, 15 lignes « ResourceExhausted » entre 16:13:00Z et 16:17:30Z, 10 pendant la mesure :
  `grpc: received message larger than max (4474511 vs. 4194304)`. La cause est celle du 02/11 : un message gRPC interne de
  Loki au-delà de 4 Mo pour une page de 1 000 lignes.
- **Non tenu** : aucune ligne longue dans les pages qui passent (100 lignes : 1 614 octets au plus, 75 433 octets en tout).
  `max_line_size` (960KB) n'est donc pas montré en cause ; le message interne (4,47 Mo pour 1 000 lignes) est bien plus gros
  que la réponse HTTP. Pourquoi cette page dépasse aujourd'hui et pas le 23/11 n'est pas mesuré.

**Correction prévue** (`journalisation.sh` seul, aucun réglage du cluster) : la pagination passe dans une fonction
`exporter_pages`, qui divise la limite de page par deux sur échec, jusqu'à 1 (trois essais à 1, puis KO), sans sauter de
page ni exclure de source. La garde « même horodatage » compare à la limite courante. « export complet » reste le juge.
Relever `grpc_server_max_recv_msg_size` dans `loki.yaml` serait un changement de configuration du cluster : non retenu sans
accord.

*Note de 2026-12-01T17:48:24Z* : correction écrite dans `journalisation.sh` (`exporter_pages`, appelée par `etape_secrets` ; shellcheck : aucun
avertissement nouveau, un de moins). Banc hors ligne
[rejeu-go-amont-l4-pages-banc.sh](rejeu-go-amont-l4-pages-banc.sh) (journal `rejeu-go-amont-l4-pages-banc.log`) : A1 à A4
(syntaxe, fonction unique, appel dans `etape_secrets`, plus de `limit=1000` fixe) ; faux Loki qui refuse les pages au-delà d'un
seuil : B1 sans refus (limite 1000), B2 seuil 300 (limite 250), B3 seuil 999, cas de la reprise (limite 500), B4 horodatages
égaux par trois (complet), B5 refus permanent (KO après deux nouveaux essais à la limite 1), B6 600 lignes au même horodatage
(KO « plus de 250 lignes au même horodatage », pas de boucle sans fin). **Bilan prédit : 25 OK, 0 KO.**

*Note de 2026-12-01T17:48:56Z* : banc lancé à 17:48:41Z sur `faa68a44` ([journal](rejeu-go-amont-l4-pages-banc.log)) : **25 OK, 0 KO, code 0,
comme prédit.**

**Deuxième reprise, prédiction** (accord « Lance, reprises comprises ») :

```
DISTRO=rke2 POUSSER_VSA=1 TAG_05=m5b-7 TAG_07D=go-amont-3 ACCORD="Lance, reprises comprises" DEPUIS='19b (L4)' mise run confiance:rejeu -- go-amont-1-reprise-2
```

- Libellé `go-amont-1-reprise-2`, `TAG_05=m5b-7` et `TAG_07D=go-amont-3` libres (`find` sous `poc/bricks`, `08/travail` et
  `05` : rien). La 08c n'est toujours pas appliquée : la reprise à « 19b (L4) » reste permise.
- R0 : les trois gardes tenues, comme à la première reprise.
- R1 : « 19b (L4) » tenue : `temoins` comme avant ; `secrets` avec au moins une ligne « limite ramenée à 500 » (la page de
  16:04:43Z est toujours dans la fenêtre), « OK   export complet », 0 ligne pour chaque motif sauf le témoin positif (au moins 1).
- Puis P5 à P18, inchangées. Durée : de l'ordre de 2 h à 3 h.
- Réserve, comme à la première reprise : ce n'est pas un rejeu d'un seul trait.

## Résultat de la deuxième reprise `go-amont-1-reprise-2` : arrêt à « 07d (scan_periodique) » (note de 2026-12-01T18:45:17Z)

Journal : [rejeu-go-amont-1-reprise-2.log](rejeu-go-amont-1-reprise-2.log), jamais réécrit. Lancée à 17:49:04Z sur
`c80be076`, **arrêt à 18:43:34Z, code 1**, dans « 07d (scan_periodique) ». 39 étapes passées (3143 s cumulées), aucun `KO`
avant l'arrêt.

- R0 tenue ; **R1 tenue en partie** : « 19b (L4) » passée en 322 s, page de 16:04:43Z ramenée à 500 lignes, 0 ligne pour chaque
  motif, témoin positif 1 ligne ; **« ÉCART export incomplet ou doublons : 303880 exportées pour 303846 »** (34 de trop, sans
  arrêt). Ce n'est pas nouveau : même sens et même ordre à chaque passage depuis le 02/11 (39, 31, puis 31 dans
  `rejeu-un-trait-1-reprise.log` l. 979), réserve « non expliquée » du README de la 19b (l. 313 et 605). La prédiction R1
  l'avait oublié. Hypothèse non mesurée : messages à saut de ligne, découpés par l'export.
- Passées ensuite sans `KO` : 07a (G1 à G8), 07b, « 10 (VSA) » (manifeste `f6442817` identique à l'archive, poussé), contrôles 6
  et 7, G6, toute la 08c (**appliquée** : une reprise ne peut plus partir d'avant), « J8 (résolveurs) », 06 (S1, entrées), B3
  (`50dc73f7`, signé par Chains), B6, puis le bloc 07d jusqu'à « 07d (declencheurs) » : builder (201 s), fermeture (150 s), deb
  reconstruit deux fois à `17cc214b` (672 s), déclencheurs (711 s).
- **Arrêt** : dans le Job de scan, tout a réussi (deb `sample-app_1.0.0-4_amd64.deb`, sha256 `b87f58bd…`, 5 vulnérabilités,
  0 KEV, attestation vérifiée sur l'hôte, referrer publié `6f83d80d…` sur `17cc214b`). Une seule mesure est en écart :
  `ÉCART deb extrait dans analyser : 0 (attendu : 1)`. `s6a.sh` cherche en dur `^DEB|sample-app_1.0.0-2_amd64.deb, sha256
  $DEB_SHA, ` (l. 367, et l. 503 pour `grafana`), avec `DEB_SHA` du deb 1.0.0-2 (`f66bbeb2`, l. 45). `variante_s6a` du script
  frère ne remplace que `DEB_REF`. **Défaut du branchement**, que le banc B12 (`d01504b2`) ne couvrait pas : il ne contrôlait
  que le digest. Le scan à faire est fait ; seule la vérification du nom est fausse.

**Correction prévue** (`rejeu-bloc.sh` seul) : `variante_s6a` remplace aussi `sample-app_1.0.0-2_amd64.deb` par
`sample-app_1.0.0-4_amd64.deb` (3 occurrences, l. 44, 367 et 503) et `f66bbeb2…` par `b87f58bd…` (`DEB_ATTENDU` de
`construction-go-4.sh` l. 71, 1 occurrence). Banc hors ligne avant la reprise.

*Note de 2026-12-01T18:46:20Z* : correction écrite dans `rejeu-bloc.sh` (`variante_s6a`, constante `DEB_FICHIER_SHA` ; shellcheck sans
avertissement). Banc hors ligne [rejeu-go-amont-b12b-banc.sh](rejeu-go-amont-b12b-banc.sh) (journal
`rejeu-go-amont-b12b-banc.log`) : A1-A2 (syntaxe, `DEB_FICHIER_SHA` égal à `DEB_ATTENDU` de `construction-go-4.sh`) ; B1-B9
(variante écrite sans KO, aucun reste de `1.0.0-2`, `f66bbeb2` ni `60f25f5c`, 7 lignes changées face à `s6a.sh`, mesure de
`periodique` et motif de `grafana` sur le deb 1.0.0-4, `DEB_SHA` de la variante) ; C1-C3 (la ligne `DEB|` réelle du Job de la
reprise, tirée du journal commité : motif de la variante 1, motif d'origine 0, ce qui reproduit l'écart). **Bilan prédit :
14 OK, 0 KO.**

Limite : le banc juge la variante et une ligne réelle, pas un nouveau Job de scan. La reprise publiera un deuxième referrer de
scan sur `17cc214b` (`s6a.sh` compte « avant + 1 », et les étapes suivantes « au moins un »).

*Note de 2026-12-01T18:46:41Z* : banc lancé à 18:46:23Z sur `83af77b4` ([journal](rejeu-go-amont-b12b-banc.log)) : **14 OK, 0 KO, code 0,
comme prédit.**

**Troisième reprise, prédiction** (accord « Lance, reprises comprises ») :

```
DISTRO=rke2 POUSSER_VSA=1 TAG_05=m5b-8 TAG_07D=go-amont-4 ACCORD="Lance, reprises comprises" DEPUIS='07d (scan_periodique)' mise run confiance:rejeu -- go-amont-1-reprise-3
```

- Libellé et TAG libres (`find` sous `poc/bricks`, `08/travail`, `05` et `07d` : rien). Reprise à l'étape en échec,
  la 08c étant appliquée : permise (zone « bloc 07d », `scan_grafana` relira les journaux de ce TAG).
- R0 : les trois gardes tenues, `entree` du script frère sous `go-amont-4` ; étapes jusqu'à « 07d (declencheurs) » sautées.
- R2 : « 07d (scan_periodique) » tenue : Job `s6a-manuel` réussi, `OK   deb extrait dans analyser : 1`, referrers « avant + 1 »
  (avant : 1), attestation vérifiée, bilan sans écart.
- Puis la fin de P13 (scan_fraicheur, entrees-scan, scan_grafana) et P14 à P18 (VSA du deb `5bca79d7`, porte, bloc 05 sous
  `m5b-8`, Kyverno, 20, fuites, CIS), inchangées. Durée : de l'ordre de 1 h à 2 h.

## Résultat du rejeu entier (note de 2026-12-01T19:07:34Z)

**Le rejeu de zéro « go-amont » est allé au bout**, en quatre journaux, jamais réécrits :
[`go-amont-1`](rejeu-go-amont-1.log) (14:38:29Z à 16:08:34Z, arrêt à « 19b (L4) »),
[`go-amont-1-reprise`](rejeu-go-amont-1-reprise.log) (16:11:00Z à 16:16:58Z, même étape),
[`go-amont-1-reprise-2`](rejeu-go-amont-1-reprise-2.log) (17:49:04Z à 18:43:34Z, arrêt à « 07d (scan_periodique) »),
[`go-amont-1-reprise-3`](rejeu-go-amont-1-reprise-3.log) (18:46:57Z à 19:06:14Z, **code 0, aucun `KO` ni `ÉCART`**, 1157 s).
Durées d'étapes cumulées : 5240 s, 0 s (aucune étape finie à la première reprise), 3143 s et 1157 s.

**Réserve principale** : ce n'est pas un rejeu d'un seul trait. Trois arrêts, trois corrections commitées avec banc et
prédiction avant chaque reprise :
1. fenêtre d'export de 736 h, au-delà de `max_query_length` : `fenetre_export` (`176026b9`) — bombe de calendrier du contrôle ;
2. message gRPC interne de Loki au-delà de 4 Mo pour 1 000 lignes : `exporter_pages` (`faa68a44`) — limite connue depuis le
   02/11, de nouveau franchie (cause du franchissement non mesurée) ;
3. nom et sha256 du deb 1.0.0-2 en dur dans `s6a.sh`, que `variante_s6a` ne remplaçait pas (`83af77b4`) — défaut du
   branchement, non couvert par le banc B12.

| # | Résultat |
|---|---|
| P1 | tenue (gardes à chaque passage : `m5b-5` à `m5b-8`, `go-amont-1` à `go-amont-4`) |
| P2 | tenue : `f5e6bcb0` reconstruite dans `j7-sample-app`, signée par Chains |
| P3 | tenue : « J8 (contrôleurs) » d'un seul trait |
| P4 | **tenue après deux corrections** : « 19b (L4) » passée à la deuxième reprise ; 0 ligne pour chaque motif, témoin positif 1 ligne ; **écart d'export de +34 lignes** (303 880 pour 303 846), de même sens qu'à chaque passage depuis le 02/11, réserve non expliquée de la 19b |
| P5 | tenue : 07a (G1 à G8), 07b (clé VEX, accès VEX) |
| P6 | tenue : VSA de la 10 `f6442817` identique à l'archive, poussée ; contrôles 6 et 7, G6 |
| P7 | tenue : 08c entière (appliquée), « J8 (résolveurs) », 06 (S1, entrées) |
| P8 | tenue : B3, fermeture `50dc73f7` signée par Chains |
| P9 | tenue : B6 |
| P10 | tenue : B5a à B5d, B4, sans `KO` |
| P11 | tenue : builder (201 s), fermeture (150 s), packaging, deb `17cc214b` reconstruit deux fois, égal à l'attendu |
| P12 | tenue : déclencheurs (711 s), sans `KO` |
| P13 | **tenue après correction** : scan de `17cc214b` (5 vulnérabilités, 0 KEV, attestation vérifiée), fraîcheur, entrees-scan, grafana « tout OK » ; deux referrers de scan sur le deb (celui de la deuxième reprise et celui de la troisième) |
| P14 | tenue : VSA du deb `5bca79d7` identique à l'octet à git, relue ; porte : deb admis, `ec` sans violation, VSA et scan ok, 0 écart |
| P15 | tenue : bloc 05 sous `m5b-8` (`70f8c412`, `6de899ac`, `333b7322`, `09838980`, rpm `07b7bd6f`) |
| P16 | tenue : Kyverno corrigé `eec37159` ; témoin officiel FAIL avec erreur interne, puis horodate PASS, sans-provenance FAIL, hors-livraison PASS |
| P17 | tenue : compte `kpi-journal` (Viewer) ; pose « tenu » ; 4 clés publiques réécrites, non commitées, « clés sans date : 4 » |
| P18 | tenue : aucun secret dans les journaux des trois VM ; CIS identique au prédit (sc-confiance 80/5/38, sc-build 20/61/42) |

**Laissé hors commit, accord nommé requis** (« Après le rejeu ») : les 5 fichiers de clés publiques réécrits
(`chains-cle-publique.pem`, `tsa-chaine.pem`, `scanner-cle-publique.pem`, `vex-cle-publique.pem`,
`g6-temoin-cle-publique.pem`) et `20-kpi/releve/dates-git.tsv` réécrit par la pose (+1 −11 : pins retirés, dont `3726ff0b`
après D2). Restent aussi : `releve-dates.py ecrire`, VEX re-signés (`5639b111` du deb perdu avec les VM ; échéance
2026-12-30), `releve-zot.sh`, le choix sur la 09. Perdus comme prévu : historiques Loki et Grafana, clé Transit `lien`,
clés `nix-transit/` et image `nix/traefik@aaebc3ab` (session Nix).

*Note de 2026-12-01T19:11:52Z, sur avis du conseiller* : le tableau ci-dessus a été écrit sur l'absence de `KO` pour plusieurs lignes.
Chaque attendu a depuis été cherché dans une ligne `OK` du bon journal, sans rien afficher de secret :
- **P4** : section `secrets` de la deuxième reprise, comptée par `awk` sans affichage : 52 comptes pour 52 fichiers de motifs,
  un seul non nul, le témoin positif. (`etape_secrets` n'échoue pas sur un compte non nul : ce compte est le vrai juge, et
  « export complet » n'arrête rien.)
- **P5** : `b799feda` (second assemblage) ; clé VEX neuve, SPKI `3254e716…` contre `aeef0a8c…` à HEAD ; G4 et le passage
  périodique sur `f5e6bcb0`.
- **P7** : `Packages` `4f2c68d6…`, « bilan : tenu ».
- **P8** : `50dc73f7` dans `08/travail/s4b-06/sources-1.digest` ; journaux `s4b-*.log` dans `rejeu-bloc-go-amont-3` (dossier du
  TAG de ce passage).
- **P9** : `builder-sans-sortie` (S4a), puis `construction-deb-sans-sortie` (S4d) dans les NetworkPolicy de `builds`.
- **P10** : les cinq tâches (`4dac0609`, `588617b8`, `ee7e49ac`, `b4635986`, `fc29f221`), les pipelines `83169ee0`,
  `271dbb2f`, `8ca3739a`, l'archive Go `2dfbca42` (deux layouts, deux poussées, égaux à l'attendu).
- **P11** : `627a3614` (signé par Chains), `e47f8719` (deux PipelineRuns), `d4b7f14c` (deux poussées), `17cc214b` (deux
  PipelineRuns signés par Chains).
- **P12** : rattrapage lancé, enveloppes de Chains sur `17cc214b` de 4 à 8.
- **P15** : les cinq digests dans des lignes `OK` des journaux `m5b-8` ; 0 `KO` ou `ÉCART` dans ces journaux.
- **P17** : 4 clés réécrites comptées, 12 fichiers posés, timer actif, 0 signature refusée ; `dates-git.tsv` réécrit (+1 −11).

Le tableau reste juste ligne à ligne. **P1 à P18 tenues**, avec les réserves écrites plus haut.

*Note de 2026-12-01T19:56:27Z* : accord nommé du propriétaire, verbatim, à 2026-12-01T19:56:13Z (journal de la session) : « Commite-les », en
réponse à « Je commite les 5 clés publiques neuves et dates-git.tsv ? ». Relus avant le commit : quatre fichiers `PUBLIC KEY`
(Chains, scanner, VEX, témoin G6) et `tsa-chaine.pem` (deux certificats), aucune clé privée ; `dates-git.tsv` est celui que la
pose a copié sur la VM (`kpi-pose.sh` l. 44 et 134). Restent sur accord nommé : `releve-dates.py ecrire`, VEX re-signés,
`releve-zot.sh`, choix sur la 09.

## Après le rejeu : VEX re-signés (prédiction de 2026-12-01T20:08:19Z), NON LANCÉE

Accord nommé du propriétaire, verbatim, à 2026-12-01T20:04:58Z (journal de la session) : « Re-signe les VEX », en réponse à
la liste des suites (« C'est une signature et un push vers Zot »). Il ne couvre pas le Job de scan qui appliquerait le VEX
(pod dans le cluster) : question à part.

**Liste recomptée à sec** (protocole, « Après le rejeu »), par lecture anonyme du vrai Zot (`192.168.161.13:5000`) le 01/12,
avant cette prédiction (heure de lecture non relevée) :
- dans `builds/` : `sample-app@f5e6bcb0…`, `sample-app-deb@17cc214b…` et `sample-app-rpm@07b7bd6f…` (le rpm n'a jamais eu de VEX) ;
- `f5e6bcb0` et `17cc214b` portent chacun 2 referrers de scan (`builds/scan/…`) et aucun VEX : aucun dépôt `builds/vex/…`
  au catalogue ;
- `3a7ca1b1`, `60f25f5c` et `734e2abd` : 404. Sans scan signé, `signer-vex.sh` les refuserait : ils ne sont pas re-signés.

Deux documents, donc : `vex/sample-app-f5e6bcb0.json` (VEX chi de l'image, validé et signé le 24/11) et
`vex/sample-app-deb-17cc214b.json` (VEX chi du deb, R9 de la 07d, signé le 30/11 sous `5639b111`).

**Dans le dépôt, avant lancement** (commités avec cette prédiction) :
- horodatages des deux documents remis à vide par `jq` (`piece8-signer.sh` l'exige et compare à `HEAD`) ; sha256 (16) obtenus :
  `4297ba587b615261` et `77068ed4b59db59c`, égaux aux valeurs validées lues dans les journaux de signature du 24/11 et du 30/11 ;
- `piece8-signer.sh` : variable facultative `SUF` dans le nom du journal (vide par défaut : comportement inchangé), car les
  journaux du premier passage existent et ne sont jamais réécrits. `bash -n` passe ; `shellcheck` : les 3 mêmes avis (info)
  qu'à `HEAD`.

**Commandes**, dans cet ordre (racine du dépôt) :
1. `SUF=2 mise exec -- bash poc/bricks/07a-sbom-grype/piece8-signer.sh prealables <document> <sha256 (16)>` pour chacun ;
2. si les deux sont sans écart : `SUF=2 ACCORD='Re-signe les VEX' mise exec -- bash …/piece8-signer.sh signer <document> <sha256 (16)>`,
   `f5e6bcb0` puis `17cc214b`.

| N° | Attendu | Confiance |
|---|---|---|
| V1 | `prealables`, chaque document : 0 écart (sha256, horodatages vides, binaire `bao`, mots de passe présents par `test -s`, `poc-vex` à 200 sur `/v2/`, juge `7dde1a8ed457f254`, redirection ouverte puis fermée, copie horodatée acceptée en code 0, `PUBLIES\|0`) | Moyenne pour « copie acceptée » : clé du scanner neuve et base de Grype du jour (le juge croise noms, alias et sous-composants avec le scan signé du rejeu) ; haute pour le reste |
| V2 | `signer`, chaque document : 0 écart ; connexion `proprietaire` en code 0, politique `vex-signature`, 900 s ; `PUBLIE\|` une fois ; révocation de soi en code 0 ; redirection fermée ; relecture `PUBLIES\|5` | Moyenne pour la connexion : OpenBao est recréé, les étapes « 07b (clé VEX) » et « 07b (accès VEX) » sont passées en code 0 dans `go-amont-1-reprise-2`, mais aucun login n'a été fait depuis |
| V3 | Zot relu après : un referrer VEX par digest dans `builds/vex/sample-app` et `builds/vex/sample-app-deb` | Haute si V2 |
| V4 | Échéances : horodatage neuf + 30 jours (vers le 2026-12-31), et non plus le 2026-12-24 ou le 2026-12-30 | Haute |

Cas d'échec : un `KO` aux préalables arrête tout, rien n'est signé. Après l'horodatage du document, un `KO` laisse le document
horodaté : il sera remis à vide par `jq` et le passage suivant prendra `SUF=3`. Le journal `KO` reste tel quel.

Ce que la signature seule ne fait pas : Grafana (« écartées par un VEX ») ne change qu'au scan suivant de chaque digest. Soit un
Job créé depuis le CronJob (accord à part), soit le passage planifié de 11:15Z le 2026-12-02.

### VEX re-signés : résultat (écrit à 2026-12-01T20:09:49Z)

Lancés sur `ad52642c`, celui de la prédiction. Un premier appel en boucle (entre 20:08:19Z, prédiction, et 20:08:39Z, premier journal ; heure non relevée) a fini en code 2 sans rien faire : sous zsh,
`set -- $a` ne découpe pas les mots ; seuls le code 2 et l'absence de journal neuf sont vus (sortie filtrée, message non relevé ; code 2 = usage dans le script, déduit). Relancé commande par
commande.

| N° | Mesure | Verdict |
|---|---|---|
| V1 | [`prealables` de `f5e6bcb0`](../../07a-sbom-grype/resultats/piece8-signer-prealables-sample-app-f5e6bcb0-2.log) (20:08:39Z) et [de `17cc214b`](../../07a-sbom-grype/resultats/piece8-signer-prealables-sample-app-deb-17cc214b-2.log) (20:08:48Z) : 10 cas, 0 écart chacun ; copie horodatée acceptée (code 0) ; `PUBLIES\|0` | tenue |
| V2 | [`signer` de `f5e6bcb0`](../../07a-sbom-grype/resultats/piece8-signer-signer-sample-app-f5e6bcb0-2.log) (20:08:55Z) et [de `17cc214b`](../../07a-sbom-grype/resultats/piece8-signer-signer-sample-app-deb-17cc214b-2.log) (20:09:08Z) : 15 cas, 0 écart chacun ; connexion `0,oui,vex-signature,900` ; `PUBLIE\|` une fois ; révocation en code 0 ; redirection fermée ; relecture `PUBLIES\|5`. Les 5 `AVIS\|renouvellement` de chaque relecture désignent le document lui-même (même horodatage), comme le 27/11 et le 30/11 | tenue |
| V3 | Zot relu à 20:09:23Z : `builds/vex/sample-app`, un referrer `8c0ac6d2231f…` de `f5e6bcb0` ; `builds/vex/sample-app-deb`, un referrer `5ef2e7c25b9c…` de `17cc214b` (bundles sigstore v0.3) | tenue |
| V4 | Horodatages 2026-12-01T20:08:59Z (`f5e6bcb0`) et 2026-12-01T20:09:11Z (`17cc214b`) ; échéances 2026-12-31T20:08:59Z et 2026-12-31T20:09:11Z (lignes `ECHEANCE\|`) | tenue |

Documents du dépôt horodatés par le script (seul champ écrit, contrôle « seuls les horodatages ont changé » OK) : sha256
`1939153e…` et `12759dce…`. Journaux : 0 ligne `jeton`, `token` ni `PRIVATE KEY` ; aucun dossier de travail restant.

**Non fait** : Grafana compte encore ces entrées comme ouvertes jusqu'au prochain scan de chaque digest (Job depuis le CronJob,
accord à part, ou passages planifiés du 2026-12-02 : `scan-sample-app` à 09:30 UTC, `scan-sample-app-deb` à 11:15 UTC, horaires et fuseau `Etc/UTC` relus dans `go-amont-1-reprise-3.log`, l. 184-185), puis `entrees-scan.sh verif` (« écartées par un VEX 5 »).

### Scans après les VEX re-signés (prédiction de 2026-12-01T20:12:53Z), NON LANCÉS

Accord du propriétaire, verbatim, à 2026-12-01T20:12:11Z (journal de la session) : « Lance les deux Jobs », en réponse à « Je lance les
deux Jobs de scan maintenant, ou on attend les passages planifiés de demain ? » (deux pods dans le cluster). Il ne couvre pas
`entrees-scan.sh verif` (ssh en lecture sur sc-stockage) : question à part.

État lu avant (kubectl, lecture) : CronJob `scan-sample-app` (30 9 * * *, Etc/UTC, non suspendu, cible `f5e6bcb0`) et
`scan-sample-app-deb` (15 11 * * *, Etc/UTC, non suspendu, cible `17cc214b`), aucun passage planifié encore (`lastScheduleTime`
vide), aucun pod dans `scan`. Derniers scans du rejeu : 5 vulnérabilités, 0 KEV, 0 écartée par un VEX, pour chacun.

Commandes, l'une après l'autre (pas deux imports de la base de Grype en même temps sur sc-confiance) :
1. `bash poc/bricks/07c-reconstruction-go/vex-apres-scan.sh poc/bricks/07c-reconstruction-go/resultats/vex-apres-scan-2.log`
2. `bash poc/bricks/07d-deb-go126/vex-go-4-apres-scan.sh poc/bricks/07d-deb-go126/resultats/vex-go-4-apres-scan-2.log`

Scripts inchangés : seuls leurs commentaires citent encore l'ancien referrer (`b139ef42`, « R9g ») ; leurs contrôles ne lisent
que le digest visé et le VEX publié.

| N° | Attendu, pour chacun | Confiance |
|---|---|---|
| S1 | Job réussi ; `VEX\|1 énoncé(s) vérifié(s), 1 retenu(s), 0 rejeté(s)` (le VEX de 20:08:59Z ou 20:09:11Z, vérifié par `vex.pub` de `scan-config`, égale à la clé VEX neuve en reprise-3) | Haute |
| S2 | `SCAN\|…, 5 vulnérabilités, 0 KEV, 5 écartée(s) par un VEX` ; `PUBLIE\|` une fois | Moyenne-haute : base de Grype du jour peut-être plus récente que celle du rejeu (une entrée neuve ne serait pas écartée) |
| S3 | Ligne `SCAN\|` du pod visible dans Grafana (Loki, auditeur) ; tableau de `vex-gabarit.sh` : « écartées par un VEX 5 » | Haute si S2 |
| S4 | Bilan de chaque script : 6 cas, 0 écart | Comme S2 |

Durée de chaque Job relevée, non prédite (2 min 12 s en R8b, plus l'import de la base, 105 s en reprise-2).

### Scans après les VEX re-signés : résultat (écrit à 2026-12-01T20:18:36Z)

Lancés sur `22c55534`, celui de la prédiction, l'un après l'autre.

| N° | Image `f5e6bcb0` ([journal](../../07c-reconstruction-go/resultats/vex-apres-scan-2.log)) | Deb `17cc214b` ([journal](../../07d-deb-go126/resultats/vex-go-4-apres-scan-2.log)) | Verdict |
|---|---|---|---|
| S1 | Job `scan-sample-app-07c-vex-201305`, 20:13:05Z à 20:15:07Z (2 min 02 s), réussi ; `VEX\|1 … 1 retenu(s), 0 rejeté(s)` | Job `scan-sample-app-deb-07d-vex4-201540`, 20:15:40Z à 20:17:43Z (2 min 03 s), réussi ; idem | tenue |
| S2 | `5 vulnérabilités, 0 KEV, 5 écartée(s) par un VEX` ; scan publié `b5541362…` | idem ; scan publié `ae8325ff…` | tenue |
| S3 | ligne du pod dans Grafana : 1 ; tableau : « écartées par un VEX 5 », les 5 en `not_affected` (20:08:59Z) | idem (20:09:11Z) | tenue |
| S4 | 6 cas, 0 écart | 6 cas, 0 écart | tenue |

Journaux : 0 ligne `jeton`, `token` ni `PRIVATE KEY`. Les 10 entrées sont écartées dans les scans signés et dans Loki.
**Non fait** : les séries de Prometheus (`entrees-scan.sh verif`, qui lit `SCANS` par ssh sur sc-stockage) ; accord à part.

### Séries de Prometheus après les scans (prédiction de 2026-12-01T20:22:20Z), NON LANCÉE

Accord du propriétaire, verbatim, à 2026-12-01T20:21:55Z (journal de la session) : « J'autorise le ssh », en réponse à « Je relis les séries de
Prometheus par ssh (entrees-scan.sh verif) ? ». Le ssh ne fait que lire `SCANS` de l'unité `fraicheur-scan` sur sc-stockage.

Condition de lancement (R9i) vérifiée sans ssh, dans Grafana par l'auditeur, à 20:22:08Z : `scan_entrees_scanne_timestamp_seconds`
vaut 1796156098 (2026-12-01T20:14:58Z) pour `builds/scan/sample-app` et 1796156254 (20:17:34Z) pour `builds/scan/sample-app-deb`,
dans les fenêtres des deux Jobs.

Commande : `mise exec -- poc/bricks/07a-sbom-grype/entrees-scan.sh verif`, sortie dans
`poc/bricks/07d-deb-go126/resultats/entrees-scan-4-verif-3.log` (en-tête : heure, HEAD, accord ; code de sortie en fin).

| N° | Attendu | Confiance |
|---|---|---|
| E1 | 44 séries `scan_entrees*` et `scan_vex*` | Haute (44 le 30/11, mêmes deux dépôts) |
| E2 | Pour chaque dépôt, séries = jq sur le scan relu : `g=Medium 3, g=Unknown 2, vex g=Medium 3, vex g=Unknown 2, correctif 5, scanne` (valeurs ci-dessus), `vex_documents 1` | Haute |
| E3 | Loki, pour chaque dépôt et ce scan : 5 lignes, 1 document VEX | Haute |
| E4 | `bilan : tenu`, code 0 | Haute |

### Séries de Prometheus après les scans : résultat (écrit à 2026-12-01T20:22:35Z)

Lancée à 20:22:26Z sur `4a671ad8`, celui de la prédiction ([journal](../../07d-deb-go126/resultats/entrees-scan-4-verif-3.log)),
fin 20:22:27Z, code 0, `bilan : tenu`.

| N° | Mesure | Verdict |
|---|---|---|
| E1 | 44 séries | tenue |
| E2 | `sample-app` : séries = jq (`g=Medium 3, g=Unknown 2, vex g=Medium 3, vex g=Unknown 2, correctif 5, scanne 1796156098, vex_documents 1`) ; `sample-app-deb` : idem, `scanne 1796156254` | tenue |
| E3 | Loki : 5 lignes et 1 document VEX pour chaque dépôt et ce scan | tenue |
| E4 | `bilan : tenu`, code 0 | tenue |

Lignes de résumé dans Loki sur 24 h : 8 (non prédit). Journal : 0 ligne `jeton`, `token` ni `PRIVATE KEY`.
**VEX re-signés : terminé.** Les 10 entrées des deux digests sont écartées par les VEX neufs dans les scans signés, Loki et
Prometheus, lus dans Grafana. Échéances : 2026-12-31T20:08:59Z (image) et 2026-12-31T20:09:11Z (deb).


## Après le rejeu : `releve-zot.sh` réécrit (note de 2026-12-01T20:34:36Z)

Accord nommé du propriétaire, verbatim, à 2026-12-01T20:29:53Z (journal de la session) : « Réécris releve-zot ». Prédiction et
résultat dans [e1-predictions.md](../../20-kpi/resultats/e1-predictions.md) (prédiction commitée avec la réécriture, `ff308d2b`) :
les 7 cas portant sur `3a7ca1b1`, `60f25f5c` et `734e2abd` (404 depuis le rejeu) sont remplacés par 3 cas d'absence ;
passage `-6` à 20:33:39Z : **16 cas, 0 écart**. Restent sur accord nommé : `releve-dates.py ecrire`, choix sur la 09 ;
poussée sur « Pousse » seulement.

## Après le rejeu : `releve-dates.py ecrire` (prédiction de 2026-12-01T20:42:34Z)

Accord nommé du propriétaire, verbatim, à 2026-12-01T20:41:17Z (journal de la session) : « releve-dates ecrire », en réponse à
« Quelle suite lances-tu ? ». L'accord ne couvre pas `verifier`.

Ce que fait le script (`poc/bricks/20-kpi/releve-dates.py`, relu) : clés publiques de `recalcul.CLES` lues à HEAD (sha256 et date
du dernier commit) ; pour chaque produit, provenance de Chains la plus récente sous `builds/`, vérifiée par cosign avec la clé
de HEAD, en lecture anonyme de Zot ; date de chaque dépendance par `date_conf` (git). Il n'écrit que
`poc/bricks/20-kpi/releve/dates-git.tsv`. Ni ssh, ni écriture dans Zot, ni pod.

Pourquoi le relevé commité (`752d2902`) est périmé : la pose l'a écrit avant le commit des clés neuves, donc ses lignes `cle`
de Chains, du scanner, des VEX et de la TSA portent les empreintes et les dates des clés d'avant le rejeu.

Calcul à sec, sur git seul : un script du scratchpad importe `recalcul` et rejoue les lignes `cle`, puis `date_conf` sur les
24 pins du fichier commité. Il sort en code 0.

| Cas | Attendu | Source | Confiance |
|---|---|---|---|
| D1 | sortie « écrit : 5 clés, 24 pins », code 0 | calcul à sec ; pins du fichier commité | moyenne |
| D2 | `chains.pub` `815d0fbe…`, `scanner.pub` `1315a256…`, `vex.pub` `89a2e030…`, `tsa.pem` `0d27011c…`, toutes datées 1796154991 (`752d2902`) | calcul à sec | haute |
| D3 | `vsa.pub` inchangée : `b3e9f64b…`, 1793700136 (`c0325ac5`, clé VSA gardée par le rejeu) | calcul à sec | haute |
| D4 | les 24 lignes `pin` identiques (valeur, date, état) | `date_conf` à HEAD égale au fichier pour les 24 ; même provenance la plus récente qu'à la pose (depuis : VEX et scans seulement) | moyenne |
| D5 | diff face à `752d2902` : 4 lignes retirées, 4 ajoutées, toutes `cle` | D2 à D4 | moyenne |

Sur un écart : rien n'est corrigé, le fichier écrit est gardé hors commit et l'écart est relevé. Reste hors de cet accord : la
copie de `dates-git.tsv` sur la VM du collecteur (`kpi-pose.sh` l. 44 et 134), qui demande un ssh.

## Résultat de `releve-dates.py ecrire` (note de 2026-12-01T20:43:10Z)

Prédiction commitée en `3122e2ed`. Lancé de 2026-12-01T20:42:43Z à 2026-12-01T20:42:50Z (bornes relevées par `date -u` dans la
commande), par `mise exec -- python3 -I poc/bricks/20-kpi/releve-dates.py ecrire`.

| Cas | Obtenu | Verdict |
|---|---|---|
| D1 | « écrit : 5 clés, 24 pins », code 0 | tenu |
| D2 | `chains.pub` `815d0fbe…`, `scanner.pub` `1315a256…`, `vex.pub` `89a2e030…`, `tsa.pem` `0d27011c…`, datées 1796154991 | tenu |
| D3 | `vsa.pub` absente du diff, donc inchangée (`b3e9f64b…`, 1793700136) | tenu |
| D4 | aucune ligne `pin` dans le diff | tenu |
| D5 | `git diff` : 4 lignes retirées, 4 ajoutées, toutes `cle` | tenu |

**D1 à D5 tenues, 0 écart.** Le relevé versionné porte maintenant les clés du rejeu. La copie sur la VM du collecteur
(`/etc/kpi/dates-git.tsv`, posée par `kpi-pose.sh`) n'est pas mise à jour : elle demande un ssh, hors de cet accord. `verifier`
n'a pas été lancé. Reste sur accord nommé : le choix sur la 09.

*Complément de 2026-12-01T20:44:38Z, sur avis du conseiller* (la section ci-dessus n'est pas réécrite) :
- **Copie sur la VM, lue dans le code et non mesurée aujourd'hui.** La pose du rejeu (`kpi-pose.sh pose_rejeu`, l. 10 à 13) a
  copié un relevé dont les lignes `cle` ne connaissent pas les 4 clés réécrites. C'est voulu par sa conception : « exactement
  autant de clés sans date que de clés différentes de HEAD ». La pose l'a mesuré : « clés sans date : 4 » (P17 plus haut).
  D'après `tools/metrics-exporter/metrics_exporter.py` (l. 22 à 24 et 257), le collecteur ne publie donc aucune série
  `kpi_cle_timestamp_seconds` pour Chains, le scanner, les VEX et la TSA, et publie `kpi_cles_non_relevees 4`. Le tableau KPI
  affiche cette série (`kpi-supply-chain.json` l. 151). La procédure écrite en tête de `kpi-pose.sh` donne la suite : après le
  commit des clés, « releve-dates.py ecrire », commit, puis « pose ». Cette pose demande sudo sur sc-stockage et un accord
  nommé. Elle refuse un relevé périmé, par `releve-dates.py verifier` (l. 76).
- **Précision.** La prédiction dit que cosign vérifie « avec la clé de HEAD ». En fait, `recalcul.cosign` lit le fichier de
  l'arbre de travail (`os.path.join(BRIQUES, cle)`) ; seule l'empreinte sha256 vient de `git show HEAD:`. Les deux étaient
  égaux ici : l'arbre était propre pour ces fichiers. Le résultat n'est pas touché.
- **Restent sur accord nommé** : la pose du relevé sur la VM (`kpi-pose.sh pose`, sudo, qui lance `verifier`), le choix sur
  la 09, et « Pousse ».

*Note de 2026-12-01T20:47:58Z* : accord nommé du propriétaire, verbatim, à 2026-12-01T20:45:26Z (journal de la session) : « Pose le relevé ».
Pose e18 tenue ([prédictions et résultats](../../20-kpi/resultats/e18-predictions.md)) : `kpi_cles_non_relevees` passe de 4 à 0
dans Grafana, et les 5 clés y sont datées. Restent sur accord nommé : le choix sur la 09, et « Pousse ».
