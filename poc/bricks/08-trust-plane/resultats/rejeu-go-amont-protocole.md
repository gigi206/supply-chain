# Rejeu de zéro « go-amont » : protocole du bloc 07d, squelette à sec (2026-12-01T07:50:18Z)

Option (b), choisie par le propriétaire le 2026-12-01T07:36:09Z ; fermeture et frontière dans l'[état des lieux](rejeu-go-amont-etat.md)
(additif de 07:49:18Z). **Squelette** : les étapes, leurs entrées et ce qui reste à relire. Aucun code n'est encore écrit ; chaque
étape aura ses prédictions avant tout lancement. Rien n'est lancé avant le relevé du scan planifié du 01/12 à 11:15Z.

Forme retenue : un **script frère** de `rejeu.sh`, appelé par lui à la place des étapes S4c à S6b de la 06, sur le modèle de
`05-rpm-mock/m5b-rejeu.sh` et `m5b-republier.sh` :
- une étape par appel ;
- un journal par étape, sous un libellé neuf à chaque tentative ;
- arrêt au premier digest différent de l'attendu.

Les scripts de mesure de la 07d ne sont pas appelés. Leurs constantes servent d'attendus.

Nom provisoire : `07d-deb-go126/rejeu-bloc.sh`.

## Avant le démontage

| N° | Étape | Contenu | À relire ou mesurer avant d'écrire |
|---|---|---|---|
| G1 | `garder` | Copier hors de `$W` ce que le bloc lit et que le rejeu ne produit pas. Empreintes épinglées, refus si une entrée manque ou diffère (modèle : `rejeu-entrees.sh garder`). | Liste exacte : ce qui, sous `$W/s4a-06`, `s4b-06` et `s4d-06`, est encore lu une fois les gardes des scripts de mesure écartées (gabarits rendus ? listes ?) ; archive Go et `.asc` (hors `$W`, à épingler seulement) |
| G2 | contrôle | Toutes les entrées de la 07d hors de git présentes et conformes. Refus avant tout démontage. | Branchement dans `rejeu.sh`, juste après `rejeu-entrees.sh garder` (l. 121-123) |

## Dans le rejeu, à la place des l. 234-266 de `rejeu.sh` (sous RKE2 et Cilium)

| N° | Étape | Produit attendu | Origine et points ouverts |
|---|---|---|---|
| B1 | 06 S1 amorce (gardée) | `amont/library/debian@7378260c` | inchangée |
| B2 | 06 entrées de l'hôte, `replacer` (gardée) | fichiers de S1 sous `$W` | inchangée ; la copie du deb de S3 devient inutile, mais sans effet |
| B3 | Variante de S4b, sources seulement | `builds/fermetures/sample-app-sources@50dc73f7` | `s4b.sh prealables` lit l'artefact de S4c (l. 41, 106), utile seulement à la fermeture deb : variante à écrire. La pipeline des sources est re-signée à chaque passage (signature non versionnée) : accord donné au lancement, comme aujourd'hui |
| B4 | Archive Go | `entrees/builders/go@2dfbca42` | logique de `entree-go.sh publier` (sans contrôle d'accord dans son code) ; archive dans `~/.cache/supply-chain-poc/10/telechargements` |
| B5 | Republication sans signature | tâches `4dac0609`, `588617b8` (06), `ee7e49ac`, `b4635986`, `fc29f221` (07d) ; pipelines `builder-sbuild:07d`, `prefetch-deb-sample-app:07d`, `sample-app-deb:07d-4` (`8ca3739a`) | fichiers signés dans git ; ordre imposé par les références ; même digest attendu qu'en service (à remesurer, comme RE1 à RE7 de M5b) |
| B6 | Réseau des PipelineRuns | règles de `pipeline-go.sh reseau`, `s4a.sh reseau`, `s4d.sh reseau` | à relire : lesquelles restent utiles sans S4a ni S4d |
| B7 | PipelineRun du builder | `builds/builders/sbuild-debian13@627a3614` | E6 de `pipeline-go.sh` ; `prefetch-deb` lit snapshot.debian.org dans le cluster |
| B8 | PipelineRun de fermeture | `builds/fermetures/sample-app-deb@e47f8719` | `fermeture-go.sh pipeline` ; mesuré identique en R4 |
| B9 | Artefact de packaging | `entrees/sample-app/packaging-deb@d4b7f14c` | depuis `poc/packaging` après la bascule ; R2 : « même digest quel que soit l'emplacement », à remesurer sur `poc/packaging` |
| B10 | PipelineRun du deb | `builds/sample-app-deb@17cc214b` | `construction-go-4.sh pipeline` ; ×2 identique en R6a |
| B11 | Déclencheurs | TriggerTemplate et CronJob de rattrapage sur la pipeline `8ca3739a` | à relire : `s4d3.sh deployer` (l. 226-229) et `declencheurs-go-4.sh gabarit` |
| B12 | Scan | CronJob `scan-sample-app-deb` sur `17cc214b`, fraîcheur, `entrees-scan pose`, Grafana | `s6a.sh periodique`, `fraicheur` et `grafana` portent sur `60f25f5c` : variantes ; attente hors de 09:00-12:59 UTC gardée |
| B13 | VSA (avec `POUSSER_VSA=1`) | VSA `5bca79d7` re-poussée, relue | bundle `e9-vsa.bundle.json` ; modèle `s6b.sh pousser_vsa` et `lire_vsa` |
| B14 | Porte | deb `17cc214b` admis | variante de `porte-go-9.sh` sans `60f25f5c` ; liste revue sans `746c2e11` ni `3726ff0b` |

## Dans le dépôt, avant le rejeu

| N° | Contenu | Point ouvert |
|---|---|---|
| D1 | Bascule de `poc/packaging` sur la variante 1.0.0-4 de la 07d | P2 de `deb-go-4.sh` cassé ensuite : réserve écrite, script de mesure figé ; `lintian.sh` de la 06 hors rejeu |
| D2 | `taches.yml` : retrait de `746c2e11` et `3726ff0b`, commentaire de la l. 110 | rendu de la ConfigMap `porte` changé : il n'est posé que par le rejeu (J6), pas sur le cluster en service |
| D3 | `g7-etat.sh` (l. 32) sur `17cc214b` | sans appelant ni timer : correction en place |
| D4 | En-têtes de `rejeu.sh` : additif daté pour le bloc 07d | contradictions de la doc touchées par le chantier seulement |

## Après le rejeu (accords nommés)

- Clés publiques relues et commitées, `releve-dates.py ecrire`, pose des KPI (procédure de la 20).
- VEX re-signés : liste à recompter à sec.
- `releve-zot.sh` réécrit (VSA et VEX de `60f25f5c` absents, `734e2abd` absent).
- La 09 : intégrée au rejeu ou refaite à la main, au choix du propriétaire, à poser à cette étape.

## Ordre de travail à sec

1. G1 et B3 (lectures de `$W` et variante de S4b), puis B5 (banc de republication dans un Zot jetable, comme M5b) ;
2. B4, B6 à B11 ;
3. B12 à B14, D1 à D4 ;
4. Prédictions du rejeu entier ; accord de lancement, avec `TAG_05` et libellé neufs, et `POUSSER_VSA=1` nommé à part.
