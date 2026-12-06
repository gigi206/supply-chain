# Auto-amorçage, Z : clôture du chantier (préparation à sec)

Écrit à sec le 06/12/2026, après « on continue ? » (2026-12-06T23:14:01Z, heure lue dans le journal de la session). Lectures du
dépôt seulement : ni Zot, ni cluster, ni VM. Le conseiller a relu l'approche avant l'écriture. **La clôture porte sur le chantier
d'auto-amorçage, pas sur la brique 16**, qui reste ouverte. Rien n'est modifié dans le doc 04, les ADR ni les README des 06, 08
et 09 avant les réponses.

## Critère du chantier, mesure par mesure

Critère écrit dans le cadrage de C ([`c-cadrage.md`](c-cadrage.md), ligne 7) et dans l'estimation ([`estimation.md`](estimation.md),
ligne 13) :

| Terme | Mesure archivée | État |
|---|---|---|
| La graine rebâtit sa propre image au bit près | V ([`v-predictions.md`](v-predictions.md), pods nus) ; R ([`r-predictions.md`](r-predictions.md), pipeline signée) : `627a3614` | tenu |
| Aucune tâche ni pipeline en service ne tire l'amorce | [`z-releve.log`](z-releve.log) : 4 fichiers signés de C2 et C3, 0 citant l'amorce ; liste de la porte, 21 références, 0 ancienne ; aucun fichier signé ancien dans les tables `F_*` ; liste posée dans la ConfigMap ([`pose-predictions.md`](pose-predictions.md)) | tenu |
| La fermeture deb en service est reproduite sans l'amorce | C6 ([`c6-predictions.md`](c6-predictions.md)) : `e47f8719` | tenu |
| Le second passage OpenPGP se fait dans la graine | [`openpgp-predictions.md`](openpgp-predictions.md) : `repetition` avec une clé jetable, 12 OK, 1 KO de forme (R-4) | tenu, avec l'écart de forme |
| Le bloc 06 du rejeu restaure la graine au lieu de copier l'amorce | `c1342317` ; bancs du script frère et du branchement ([`c45-predictions.md`](c45-predictions.md), X-4 et X-5) | **écrit et tenu au banc, rejeu réel non joué** |

## Relevé à HEAD ([`z-releve.py`](z-releve.py), [`z-releve.log`](z-releve.log))

Joué sur `6a84a049`, le 06/12 à 23:18:32Z, hôte seul (`git grep`), règles de classe écrites et commitées avant le lancement.
610 lignes dans 197 fichiers citent `7378260c`, `trixie-20261104`, `amont/library/debian` ou `oci/amont` :

| Lignes | Fichiers | Classe |
|---|---|---|
| 527 | 145 | texte ou journal |
| 32 | 29 | autre image du cache `oci/amont` (pas l'amorce trixie) |
| 21 | 10 | scripts de ce chantier (lectures, bancs, outils) |
| 17 | 10 | **étapes closes**, interdites après le 09/12 si rejouées : `06/s1.sh`, `s2.sh`, `s5.sh` ; `07d/builder-go.sh`, `openpgp-go.sh`, `openpgp-go-4.sh` (lancé seul) ; `09/o2.sh`, `o2-releve.sh`, `o4.sh`, `o4-releve.sh` |
| 3 | 2 | bancs ou lectures archivés |
| 3 | 3 | fichiers signés anciens, hors liste et hors tables `F_*` |
| 3 | 2 | scripts repris par le rejeu, ligne hors des étapes jouées (`06/s4a.sh` ligne 43, `07d/pipeline-go.sh` lignes 347 et 348, lus en C45) |
| 2 | 2 | commentaires (`taches.yml` ligne 51, en-tête historique de `prefetch-deb` ; modèle `06/builder/prefetch-deb.yaml`) |
| 1 | 1 | texte remplacé par une variante (`rejeu-bloc.sh`, `DEB_M`) |
| **1** | **1** | **hors classe** : `05-rpm-mock/sante.sh` ligne 39 |

- **Hors classe, lu après le relevé** : `sante.sh` est l'audit de santé des briques 05 et 06 (05/11). Son étape `signatures` lit
  l'index et les manifestes de `debian:trixie-20261104-slim` sur docker.io (`crane`, `cosign tree`), sans tirer de couche ni
  exécuter l'image. Aucun script du rejeu ne l'appelle. **Classe ajoutée après coup** : « audit clos, manifestes lus seulement ».
  Le journal garde la ligne `KO`.
- **Commentaires en retard**, relevés par le même script : l'en-tête de `08-trust-plane/rejeu.sh` (lignes 38, 54 et 106) décrit
  encore le bloc 06 avec « S1 amorce ». Les lignes jouées (272, 281) sont à jour. De même, le README de la 08 (ligne 2328) cite
  encore `s1.sh amorce`.
- **Le rejeu n'exige plus l'amorce dans le cache de l'hôte** : `rejeu-entrees.sh` (06) ne la cite pas, et `etape_entree` de
  `rejeu-bloc.sh` contrôle la graine.

## Réserves

1. **Rejeu réel non joué** depuis C5 (`c1342317`) ni depuis OpenPGP (`1d096161`). L'étape `graine`, les nouvelles pipelines et la
   variante d'OpenPGP ne sont mesurées qu'au banc ou par des passages isolés.
2. **V0 non joué** (témoin à amorce constante) : limite écrite de V.
3. **« La porte refuse les anciennes tâches »** : mesuré au banc seulement, pas dans le cluster (pose).
4. **`signer` avec la clé du PoC dans la graine** : non mesuré ; seul un rejeu réel le jouera.
5. **Racine de signature de la 09** (`09/o2/racine-debian13`) : bâtie depuis l'amorce (génération 0), gardée dans le cache de
   l'hôte, que le rejeu garde (cadrage, ligne 56). La rebâtir depuis la graine serait une signature de plus : hors de ce chantier.
6. **`Check-Valid-Until "false"`** dans cette racine, choix d'`o2.sh` pour lire l'instantané figé : ouvert depuis O
   ([`o-question.md`](o-question.md), ligne 120), jamais tranché. Sans effet aujourd'hui (aucun `Valid-Until` dans les dépôts du
   PoC, `o-lectures-5.log`).
7. **Provenance de la graine** : après un rejeu de zéro, la clé de Chains change. Les enveloppes gardées par G1 restent signées
   par l'ancienne et reviennent sous l'étiquette `.att` du produit, à côté des nouvelles (cadrage, lignes 139 à 145 ; C1,
   ligne 80). La provenance de R nomme la graine sous `builds/builders/…` (C6, R).
8. **Étapes closes** (10 fichiers) et `openpgp-go-4.sh` lancé seul tirent encore l'amorce : interdites après le 09/12 si
   rejouées. `sante.sh` en lit les manifestes.
9. **Zot** : la copie de l'amorce sous `amont/library/debian` et les anciens bundles (`prefetch-deb@4dac0609`,
   `construire-builder@ee7e49ac`, anciennes pipelines) y restent. État **non relu**, hors de ce jalon ; `06/s1.sh` (ligne 22)
   note que Zot n'autorise pas la suppression.
10. **Banc de la 09 du rejeu** archivé, non rejoué (A6 et A7 changeraient).
11. **R-4 d'OpenPGP** : `KO` de forme au journal (gpgv à version vide), expliqué par le `dpkg-query` de l'hôte.

## ADR

- **ADR 0003, ligne 121** (relecture promise en Z) : relu, **sans modification proposée**. Il dit que les racines de signature
  sont construites depuis les dépôts signés figés, « chaque image d'amorce ne servant qu'une fois ». C'est encore le cas : la
  racine de la 09 a été bâtie une fois depuis l'amorce, et le second passage de vérification n'emploie plus l'amorce depuis
  OpenPGP. Sa cible de production (racines produites par la plateforme) reste ouverte ; la graine pourrait en tenir le rôle, ce
  qui n'est pas mesuré.
- ADR 0007 : ses mentions d'amorce visent l'amorce Rocky de la 05. Non concerné.

## Textes proposés (appliqués seulement après les réponses)

- **Doc 04, ligne 223** : additif daté à la fin de l'additif « Amorce trixie » : auto-amorçage fait (critère tenu, V et R) ;
  l'amorce n'a plus de rôle dans les tâches, pipelines, liste de la porte et rejeu en service ; **portée de l'interdit selon la
  question 1**. Ligne 195 (image Debian) : renvoi à cet additif.
- **README de la 06** : additif daté : `prefetch-deb` et `construire-builder` en service ont la graine pour image (16/C2) ; S1
  `amorce` remplacée dans le rejeu par l'étape `graine`.
- **README de la 08** : additif daté après la ligne 2328 (`s1.sh amorce` remplacé par `graine` depuis `c1342317`), en signalant
  les commentaires en retard de `rejeu.sh` (lignes 38, 54, 106). Les commentaires de `rejeu.sh` ne sont pas modifiés : le banc du
  branchement compare ce fichier à HEAD.
- **README de la 09** : additif daté : second passage du rejeu dans la graine (OpenPGP de la 16) ; racine de signature
  génération 0 et `Check-Valid-Until` en réserves.
- `docs/03` ligne 41, README de la 16 ligne 118, `q-amorce-trixie.md` ligne 85, `estimation.md`, `chrono.tsv` : clôture et
  temps de Z.

Prédictions de l'application : `docs/03` reste à 177 lignes (ligne 41 modifiée en place) ; doc 04 au même nombre de lignes
(additifs dans les cellules) ; `make reuse` conforme ; `tools/secrets-depot.sh` sans secret ; un commit.

## Question 1 : portée de l'interdit après la clôture

La réponse à la question 7 (« Passages seuls (Reco.) », 2026-12-05T12:04:12Z) interdit, après le 09/12 et « jusqu'à la fin de
l'auto-amorçage », les seuls passages qui tirent l'amorce. Elle ne dit pas ce qui vaut après la fin.

1. **Garder pour les étapes closes (Reco.)** : après la clôture, l'amorce n'a plus de rôle en service ; l'interdit reste pour les
   10 étapes closes et `openpgp-go-4.sh` lancé seul, tant que debuerreotype est « Risqué ». C'est la règle « rien de Risqué »
   appliquée aux scripts qui restent dans le dépôt.
2. **Lever l'interdit** : rejouer une étape close redeviendrait permis, avec une image issue d'un projet « Risqué ». Non
   recommandé.

## Question 2 : clôture (posée après la réponse à la question 1, dont dépend le texte du doc 04)

1. **Clore avec réserves (Reco.)** : application des textes proposés, réserves 1 à 11 écrites. Le rejeu réel viendra à la
   prochaine occasion de rejeu de zéro, sous ses propres accords.
2. **Rejouer d'abord** : rejeu de zéro avant la clôture. Prix : le précédent a pris 2 h 39 min d'étapes de rejeu (01/12, `08-trust-plane/resultats/rejeu-go-amont-etat.md`, ligne 308), avec démontage
   et reconstruction des VM, signatures, écritures dans Zot et perte de Loki, de Zot et des VSA ; chaque étape sous son accord.

## Temps

Segment ouvert à 2026-12-06T23:14:01Z (« on continue ? »).
