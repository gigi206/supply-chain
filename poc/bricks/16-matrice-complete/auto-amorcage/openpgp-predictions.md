# Auto-amorçage, OpenPGP : second passage de vérification dans la graine (second commit après C4 + C5)

Écrit à sec le 06/12/2026, après « continue » (2026-12-06T22:36:39Z, heure lue dans le journal de la session). Lectures du dépôt
et de l'hôte seulement : ni Zot, ni cluster, ni VM, ni clé, ni signature. Le conseiller a relu l'approche après les premières
lectures, avant l'écriture : outil propre à la 16 au lieu des `rep()` de `c45-banc.sh`, deb d'entrée pris dans la copie de l'hôte
(aucune requête vers Zot), correction des `./` mesurée par un banc à part, prédictions de `repetition` au-delà du seul compte des
`OK`, liste complète des commandes de l'accord.

## Ce que fait ce jalon

- **Décision O** (« Graine (Reco.) », 2026-12-05T21:18:03Z, [`o-question.md`](o-question.md)) : après le 09/12, le second passage
  de vérification du dépôt apt signé se fait dans la couche racine `999a0ae4…` de `sbuild-debian13@627a3614`, extraite à neuf, à
  la place de l'amorce `7378260c…`.
- **Découplé de C4 + C5** ([`c45-predictions.md`](c45-predictions.md), section « Découplage d'OpenPGP ») : le rejeu en service
  vérifie encore dans l'amorce, tirée du cache de l'hôte. Ce jalon ajoute les remplacements à `variante_openpgp` de
  [`rejeu-bloc.sh`](../../07d-deb-go126/rejeu-bloc.sh), dans un second commit, **après** une `repetition` mesurée.
- **Portée** : seule la variante du rejeu passe à la graine. `openpgp-go-4.sh`, `openpgp-interne-4.sh`, `o2-interne.sh` et la
  racine Debian de la 09 ne changent pas. Ce resserrement est écrit dans le cadrage de C ([`c-cadrage.md`](c-cadrage.md),
  lignes 45, 51 et 71) : `openpgp-go.sh` et `o4.sh` sont des étapes closes, intouchées, et `openpgp-go-4.sh` n'est changé que par
  substitution dans `variante_openpgp`. La réponse O (`o-question.md`) les nommait tous comme touchés en C.
- **Commentaires de `c1342317`** relus par grep (`rejeu-bloc.sh` lignes 91 et 92, `rejeu.sh` lignes 280 et 281) : aucun ne dit que
  le second passage vérifie encore dans l'amorce. Rien à mettre à jour.

## Lectures (hôte seul, dans ce tour, avant l'écriture)

Couche racine `999a0ae4…` de la graine, lue en flux (`tar -t`, `tar -xO` de `var/lib/dpkg/status` et `etc/passwd`), rien
d'extrait :

| | Graine, couche racine | Amorce (journal du rejeu go-amont-3, lignes 77 à 91) |
|---|---|---|
| entrées | 12 053, **toutes en `./`** | 3 271, sans `./` |
| `sqv`, `gpg`, `default-sequoia.config`, `etc/passwd` | présents **sous `./`** | sqv, sequoia, passwd présents ; gpg absent |
| `gpgv`, `docker-clean` | absents | gpgv absent ; docker-clean présent |
| apt, sqv, gnupg (dpkg) | 3.0.3 ; 1.3.0-3+b2 ; 2.4.7-21+deb13u1 | 3.0.4 ; 1.3.0-3+b2 ; absent |
| `_apt` dans `etc/passwd` | 1 ligne | 1 fichier passwd |
| `./dev/…` | 14 entrées, dont les 8 fichiers spéciaux de la couche ; `--exclude='dev/*'` en retire 14 sur 14 (`tar -t`) | — |

Ces valeurs recoupent [`o-lectures.log`](o-lectures.log) à [`o-lectures-5.log`](o-lectures-5.log) (05/12). Aucun fichier spécial
hors de `./dev/`.

**Conséquences pour la variante d'`openpgp-go-4.sh`** :
- `extraire()` (ligne 85) : l'exclusion `dev/*` retire aussi `./dev/…` (mesuré par `tar -t`). Rien à changer.
- `couche()` (ligne 75) : exige une seule couche ; la graine en a deux. Remplacement prévu en C5, dont la forme est corrigée plus bas.
- **Préalables, lignes 195 à 202** : les tests `grep -x "$p"` et `grep -x 'etc/passwd'` échouent sur des noms en `./`. Ils
  donneraient « absent » partout et « 0 fichier passwd ». Ces lignes ne servent qu'aux **préalables**, que le rejeu joue
  (`openpgp_prealables`), pas à `repetition`.

## Correction retenue

Un septième remplacement, à la ligne 195 seulement, **après** les trois de `$OCI/library/debian` : la liste `t` est lue sans le
`./` de tête (`| sed "s#^[.]/##"`). Les lignes 196 à 202 restent telles quelles.
- La ligne 195 porte déjà un des trois remplacements de `$OCI/library/debian` : le diff de la variante reste à **10 lignes
  retirées et 10 ajoutées** (4 de la variante en service, 6 de C5), et non 11.
- Le script tourne sous `set -euo pipefail` (ligne 30) : un `tar` en échec dans le tube donne encore la ligne `KO` (mesuré par
  B-8).

Un seul outil, [`openpgp-inserer.py`](openpgp-inserer.py), insère les 7 lignes (2 de commentaire, 5 appels de `remplacer_texte`
pour 7 occurrences) dans `variante_openpgp`. Il sert au banc, sur une copie, puis au second commit, sur le fichier du dépôt. La
valeur de `DEB_M` y est lue dans `openpgp-go-4.sh`, jamais recopiée. Il refuse une seconde insertion.

`c45-banc.sh` n'est pas repris : ses `rep()` s'ancraient sur le `rejeu-bloc.sh` d'avant `c1342317`.

**Écart au dessin de C5** (point 5 de `c45-predictions.md`), relevé par le conseiller après `1afedf1d` : l'assertion « deux couches,
racine en tête » aurait aussi frappé `couche()` à la **ligne 186 des préalables**, qui lit l'artefact du deb `17cc214b`. Celui-ci
n'a qu'une couche (manifeste relu sur l'hôte dans la disposition gardée par la 07d : sha256 égal au digest, 1 couche). Les
préalables du rejeu se seraient arrêtés sur `couche unique de l'artefact`, et `openpgp_signer` n'aurait plus eu de deb. Le banc de
C5 ne passait pas par cette ligne. **Correction** : l'assertion exige deux couches, racine en tête, si le manifeste est celui de la
graine, et une couche unique sinon. Le diff reste à « 10 10 ». `couche()` de la variante admet donc aussi l'amorce : ce qui
l'écarte, ce sont `OCI` et `DEB_M` (B-3).

## Banc sur l'hôte seul ([`openpgp-banc.sh`](openpgp-banc.sh))

Précédent D2 : joué **avant la question**, une fois commité et relu par le conseiller. Sur des copies, sous
`~/.cache/supply-chain-poc/16/openpgp-banc`, effacé à la fin. Aucune extraction, aucun espace de noms, aucune clé.

| N° | Mesure | Prédiction | Confiance |
|---|---|---|---|
| B-0 | `rejeu-bloc.sh`, `openpgp-go-4.sh`, `openpgp-inserer.py`, `openpgp-banc.sh` égaux à HEAD | 0 ligne de `git status` | haute |
| B-1 | insertion sur une copie : lignes retirées, ajoutées ; `bash -n` ; seconde insertion | « 0 7 0 » ; refusée | haute |
| B-2 | `variante_openpgp` de la copie (sous `set -e`) : code ; lignes `KO` ; ligne de syntaxe | « 0 0 1 » | haute |
| B-3 | diff `openpgp-go-4.sh` / variante ; occurrences `library/debian`, `sbuild-debian13`, retrait des `./` ; lignes `OCI=` et `DEB_M=` | « 10 10 » ; « 0 3 1 » ; disposition des graines et `627a3614…` | haute |
| B-4 | `couche()` de la variante sur la graine ; sur l'artefact du deb (ligne 186) | `999a0ae4…` (64 caractères) ; couche égale à celle de `couche()` d'origine, qui ne contient que `sample-app_1.0.0-4_amd64.deb` | haute |
| B-5 | témoins de `couche()` : d'origine sur la graine ; de la variante sur l'amorce ; d'origine sur l'amorce | « refus admis admis » | haute |
| B-6 | lignes 193 à 202 de la variante, jouées sur la graine : code et `KO` ; manifeste et entrées ; présences ; passwd | « 0 0 » ; « 1 12053 » ; sqv, gpg, sequoia présents, gpgv et docker-clean absents ; « 1 ligne(s) … 1 fichier passwd » | haute |
| B-7 | témoin sans retrait des `./` ; contrôle positif : lignes d'origine sur l'amorce | tout absent et « 0 fichier passwd » ; égal au journal du rejeu go-amont-3 (3271, docker-clean présent) | haute |
| B-8 | ligne `t=` de la variante sur une couche absente | `KO   tar -t de la couche : code 2` | haute |

Bilan prédit : **17 OK, 0 KO** (B-1, B-4 et B-7 en deux lignes, B-3 en trois, B-6 en quatre).

**Résultat** ([`openpgp-banc.log`](openpgp-banc.log), joué sur `7e25566f` de 2026-12-06T22:51:04Z à 22:51:06Z) : **17 OK, 0 KO**,
toutes les prédictions tenues. Le témoin sans retrait des `./` donne bien « absent » partout et « 0 fichier passwd » ; le contrôle
positif sur l'amorce redonne les valeurs du rejeu go-amont-3. Dossier de banc effacé. Le conseiller a relu le banc avant les
retouches de `7e25566f`, pas après.

## Mesure par `repetition` (sous accord)

Un script `openpgp-repetition.sh`, **écrit après l'accord**, commité et relu par le conseiller avant tout lancement :
1. contrôles : HEAD sans modification des trois fichiers de B-0 ; `openpgp-banc.log` à 0 KO ; dossier de travail absent ;
2. variante construite comme au banc (copie de `rejeu-bloc.sh`, `openpgp-inserer.py`, `variante_openpgp`), avec `TD` et `RB` sous
   `~/.cache/supply-chain-poc/16/openpgp`, et `RB` créé d'avance (la variante ne crée pas `R` : sans lui, `tee` échouerait et
   l'étape sortirait en KO après la signature) ; sha256 de la variante noté au journal ;
3. deb d'entrée : copie de `~/.cache/supply-chain-poc/07d/openpgp-go-4-entree/deb/sample-app_1.0.0-4_amd64.deb` (emplacement
   stable du deb `17cc214b`, tiré de Zot par les préalables de la 07d) dans l'entrée de la variante, contrôlée par sha256
   (`b87f58bd…`). **Aucune requête vers Zot** ; `chaine()` recontrôle ce sha256 ;
4. `bash <variante> repetition` : clé **jetable** créée dans la racine Debian de la 09 (RSA 4096, 2 jours), signature du dépôt,
   vérification dans la racine puis dans la couche racine de la graine extraite à neuf, sans réseau ;
5. journal recopié dans `auto-amorcage/openpgp-repetition.log`, `$HOME` remplacé par `~` dans le tube ;
6. effacement du dossier de travail **dans l'espace de noms** (`unshare --map-auto --map-root-user find
   ~/.cache/supply-chain-poc/16/openpgp -delete`, chemin littéral), dont la clé privée jetable (`repetition-secrets`), la couche
   extraite (`repetition-vierge`), les dossiers d'apt et le dépôt signé ; puis contrôle d'absence.

### Prédictions

Référence : [`openpgp-go-4-repetition.log`](../../07d-deb-go126/resultats/openpgp-go-4-repetition.log) (07d, 27/11 : 66 OK, 0 KO,
second passage dans l'amorce).

| N° | Mesure | Prédiction | Confiance |
|---|---|---|---|
| R-1 | `repetition` : code ; lignes `OK`, `KO`, `ÉCART` du journal | « 0 » ; 66, 0, 0 (K3 compris) | haute |
| R-2 | extraction | `OK   couche 999a0ae45936 de 627a3614d734 extraite dans ~/…/repetition-vierge` | haute |
| R-3 | ligne `tar : code` (fichiers spéciaux) | absente | moyenne |
| R-4 | `outils (amorce)` | apt 3.0.3 ; sqv 1.3.0-3+b2 ; gnupg 2.4.7-21+deb13u1 ; gpgv non trouvé ; `/usr/bin/sqv présent`, `/usr/bin/gpgv absent` | haute |
| R-5 | P5 dans la graine | `OK   P5 (amorce)`, refus nommant `/usr/bin/sqv` (2 fois) | haute |
| R-6 | suite des lignes `OK` normalisées | égale à celle du journal de la 07d (66 lignes) | moyenne |
| R-7 | contrôles sur l'hôte | 4 deb téléchargés égaux à `b87f58bd…` (racine et graine, `depot` et `sans-inrelease`) ; deb du dépôt inchangé ; aucun en-tête de clé privée | haute |
| R-8 | journal archivé | aucun `$HOME`, aucune adresse, aucun bloc OpenPGP armuré | haute |
| R-9 | effacement | `~/.cache/supply-chain-poc/16/openpgp` absent | haute |
| R-10 | dépôt après la mesure | seul `openpgp-repetition.log` est nouveau (hors `01-forgejo-sync/README.md`) | haute |

**Normalisation de R-6**, fixée avant la mesure : sur chaque ligne qui commence par `OK`, dans cet ordre, (1) toute suite d'au
moins 12 chiffres hexadécimaux (majuscules ou minuscules) bornée par des caractères non alphanumériques devient `H` ; (2) toute
taille `[<nombre> B]` ou `[<nombre> kB]` devient `[N]` ; (3) toute suite qui commence par `/` ou `~` et va jusqu'à l'espace
suivant devient `P`. Les deux suites de lignes ainsi normalisées sont comparées dans l'ordre.

La confiance de R-6 est moyenne : une ligne de plus ou de moins dans la graine (par exemple un `chown _apt` refusé) déplacerait la
suite sans changer les verdicts.

## Second commit (si R-1 à R-10 sont conformes)

- `openpgp-inserer.py` appliqué à `07d-deb-go126/rejeu-bloc.sh` du dépôt ;
- contrôle : la variante produite par la fonction commitée, construite avec les **mêmes `h`, `TD` et `RB`** que la variante
  mesurée (ses chemins y sont écrits en clair), a le même sha256 que celle-ci (empreinte notée par le script de mesure) ;
  `bash -n` de `rejeu-bloc.sh` ;
- mises à jour : `docs/03` ligne 41, README de la 16, `q-amorce-trixie.md`, `c45-predictions.md` (note datée), `estimation.md`,
  `chrono.tsv` ;
- `make reuse` et `tools/secrets-depot.sh` avant le commit.

Le banc de la 09 du rejeu (`08-trust-plane/resultats/rejeu-go-amont-09-banc.sh`, contrôle A6 « 4 4 ») est archivé et n'est pas
rejoué : il passerait à « 10 10 ».

## Limites

- **Le second passage n'apporte plus apt 3.0.4** : graine et racine de la 09 ont les mêmes binaires d'apt et de sqv
  (`o-lectures-2.log`). Il reste « racine neuve, configuration d'apt de Debian, gpgv absent ». C'est la conséquence de la décision
  O, pas une question rouverte.
- **Préalables de la variante non joués en entier** : leurs lignes 181 à 189 tirent le deb de Zot (`oras cp`). Par rapport à
  la variante en service, que le rejeu go-amont-3 a jouée, elles ne diffèrent que par `couche()` (ligne 186), mesurée sur la
  disposition gardée par la 07d (B-4). Les lignes 193 à 202 sont mesurées par B-6.
- **`signer` avec la clé du PoC dans la graine n'est pas mesuré** : seul un rejeu réel le jouera.
- Les libellés « amorce Debian 13 » des journaux restent : c'est du texte.
- **Lancés seuls**, `openpgp-go-4.sh`, `openpgp-go.sh` (07d) et `o4.sh` (09) extraient encore l'amorce : ils restent interdits
  après le 09/12 (cadrage de C, ligne 51).
- **Le banc de la 09 du rejeu** (`rejeu-go-amont-09-banc.sh`, contrôles A6 et A7) reste archivé, non rejoué : c'est un choix.

## Branches d'échec

- **Banc en écart** : on corrige l'outil ou les prédictions, journal renommé en `-passageN`, et rien n'est demandé avant un banc
  conforme.
- **`repetition` en échec ou en écart** (KO, `ÉCART P5`, R-4 différent) : aucun second commit. OpenPGP reste sur l'amorce dans le
  rejeu, interdit après le 09/12 ; c'est une décision avec toi.
- **Effacement incomplet** (R-9) : arrêt, la clé jetable expire en 2 jours ; décision avec toi avant tout autre effacement.

## Ce que l'accord couvrirait

Commandes, dans l'ordre :
1. écriture et commit d'`openpgp-repetition.sh` (normalisation de R-6 comprise), relecture par le conseiller, recommit ;
2. copie du deb d'entrée depuis le cache de la 07d (`07d/openpgp-go-4-entree/deb/`, lecture seule) vers le dossier de travail ;
3. `repetition` de la variante : création de la clé jetable, **signature** du dépôt par cette clé, vérifications dans la racine
   de la 09 et dans la couche racine de la graine, sans réseau (3 s pour la 07d, de 16:27:40Z à 16:27:43Z le 27/11) ;
4. copie du journal, effacement du dossier de travail dans l'espace de noms, contrôle d'absence ;
5. si tout est conforme, le **second commit** décrit plus haut, qui modifie `07d-deb-go126/rejeu-bloc.sh` (brique 07d close ; le
   cadrage de C, ligne 42, l'inscrit comme modifié en C5).

**En cas d'échec** : `repetition-secrets` (clé privée jetable) est effacé dans tous les cas, par un piège de sortie. Le reste du
dossier de travail (dépôt signé, couche extraite, dossiers d'apt) est gardé pour le diagnostic jusqu'à ta décision ; le journal est
recopié dans le dépôt.

Il ne couvre ni `signer` avec la clé du PoC, ni Zot, ni le cluster, ni les VM, ni le rejeu réel, ni la poussée.

## Question

**Lancer `repetition` d'OpenPGP dans la graine ?**
1. **Lancer (Reco.)** : tout ce que liste « Ce que l'accord couvrirait », second commit compris si R-1 à R-10 sont
   conformes. C'est la seule mesure qui montre que la vérification tient dans la couche racine de la graine avant le 09/12.
2. **Reporter** : rien n'est lancé. Le rejeu garde le second passage dans l'amorce : son étape `openpgp_signer` ne pourra
   plus tourner après le 09/12, jusqu'à ce jalon.

## Accord

« Lancer (Reco.) », verbatim ; question posée à 2026-12-06T22:55:22Z, réponse reçue à 22:55:40Z (heures lues dans le journal de
la session).

## Script

[`openpgp-repetition.sh`](openpgp-repetition.sh), écrit après l'accord (`78b8307d`). Le conseiller l'a relu et l'a fait retoucher
avant tout lancement (`fd2419a6`, non relu après retouche) : l'affichage du diff de R-6 sortait du script sous `errexit` ; le délai
interne est ramené à 300 s ; le sha256 de la copie de `rejeu-bloc.sh` après insertion est noté ; les fichiers sont contrôlés
inchangés depuis le commit du banc ; l'étape `effacer` finit par le test des KO.

## Résultats

Étape `mesure` jouée sur `fd2419a6`, de 2026-12-06T23:01:57Z à 23:02:02Z ; `repetition` de la variante de 23:01:58Z à 23:02:02Z,
code 0 ([`openpgp-repetition-mesure.log`](openpgp-repetition-mesure.log), [`openpgp-repetition.log`](openpgp-repetition.log)).
**12 OK, 1 KO.**

- **Conformes** : R-1 (code 0 ; 66 OK, 0 KO, 0 ÉCART), R-2 (couche `999a0ae45936` de `627a3614d734` extraite), R-3 (aucune
  ligne `tar : code`), R-5 (P5 dans la graine : refus nommant `/usr/bin/sqv`, 2 fois), **R-6** (66 lignes `OK` normalisées,
  égales à celles de la 07d), R-7 (4 deb téléchargés égaux à `b87f58bd…`, deb du dépôt inchangé, aucun en-tête de clé privée),
  R-8 (journal sans `$HOME`, sans adresse, sans bloc armuré), R-10.
- **R-4 en écart, sur une sous-mesure** : la ligne `outils (amorce)` porte `apt 3.0.3;gnupg 2.4.7-21+deb13u1;gpgv ;sqv 1.3.0-3+b2`.
  Apt, sqv et gnupg sont aux versions prédites ; `/usr/bin/sqv présent` et `/usr/bin/gpgv absent` aussi. Mais gpgv paraît avec
  une version vide, et non sous la forme `no packages found matching gpgv` de l'amorce (journal de la 07d, ligne 250), que la
  prédiction attendait.
  - Lu ensuite sur l'hôte, dans la couche racine : gpgv n'est **ni dans `var/lib/dpkg/status` ni dans `available`** ; trois
    paquets installés le citent (`gnupg` et `dpkg-dev` en Recommends, `libdpkg-perl` en Suggests).
  - **Explication probable, non mesurée** : `dpkg-query -W` affiche avec une version vide un paquet non installé que des
    relations citent. C'est la forme de `gnupg ` dans la ligne de l'amorce, où gnupg n'est pas installé.
  - Sur le fond, gpgv n'est pas installé dans la graine, et le vérificateur employé est sqv (R-5). L'écart tient à la forme
    prédite.
- **R-9 non joué** : la branche d'échec garde le dossier de travail (381 Mo sous `~/.cache/supply-chain-poc/16/openpgp` : dépôt
  signé, couche extraite, dossiers d'apt). Le piège a effacé `repetition-secrets` (clé privée jetable), absent après la sortie.
- **Second commit non fait** : la branche d'échec écrite le suspend sur un écart en R-4. Décision avec toi.
- **Écart de prédiction** : `openpgp-repetition-mesure.log`, journal du script, n'était pas nommé dans R-10 ; le script l'exclut
  du compte.
- Empreintes notées au journal : copie de `rejeu-bloc.sh` après insertion `781f326d…` (contrôle du second commit), variante
  `56dff0b4…`.

### Lectures après coup, non prédites (avant la seconde question)

Demandées par le conseiller après `c0e48fa9`, faites sur l'hôte seul ; aucune nouvelle signature.

- **Journaux entiers comparés** (07d et graine, 412 lignes chacun). La règle n'est pas celle de R-6 : toutes les lignes, pas
  seulement les `OK` ; heures ISO, dates RFC 2822, dates `créée`/`expire`, octets `begin of digest` et suites d'au moins
  **8** chiffres hexadécimaux normalisés, en plus des tailles et des chemins. Résultat : **2 lignes différentes**, l'ancienne et
  la nouvelle ligne `outils (amorce)`. Sans les trois motifs de date et d'octets, 46 lignes diffèrent : 44 portent des dates ou
  des octets de signature (nouvelle clé, nouvelle heure).
- **Version vide de gpgv**, mesurée avec le **`dpkg-query` 1.23.7 de l'hôte, pas celui de la graine**, sur une copie de
  `var/lib/dpkg/status` de la couche racine (`--admindir`, dans le scratchpad, effacée) : `apt 3.0.3;gnupg 2.4.7-21+deb13u1;gpgv
  ;sqv 1.3.0-3+b2`, la ligne du journal. Témoin, la même base sans `gnupg`, `dpkg-dev` et `libdpkg-perl` : « aucun paquet ne
  correspond à gpgv ». La version vide vient donc des paquets qui citent gpgv.
- **`shellcheck`** sur `rejeu-bloc.sh` de HEAD et sur la copie insérée gardée (`781f326d…`) : code 0, aucune ligne, pour les
  deux. Avec B-1 (`bash -n`, 0 ligne retirée, 7 ajoutées), les bancs du script frère (`rejeu-go-amont-bloc-banc.sh`, aucune
  mention d'OpenPGP) et du branchement (`rejeu-go-amont-branchement-banc.sh` : noms d'étapes seulement, inchangés) ne sont **pas
  rejoués** : l'insertion ne touche que le corps de `variante_openpgp`, qu'aucun des deux ne lit. Le banc de la 09
  (`rejeu-go-amont-09-banc.sh`) reste archivé ; rejoué, il changerait en A6 (« 10 10 ») et en A7 (remplacements comptés).

## Seconde question : suite après l'écart de forme de R-4

R-4 reste `KO` au journal ; `mesure` n'est pas rejouée (ce serait une nouvelle signature).

1. **Appliquer (Reco.)** : étape `effacer` (journal `openpgp-repetition-effacer.log`) ; `openpgp-inserer.py` sur
   `07d-deb-go126/rejeu-bloc.sh` du dépôt ; mises à jour (`docs/03` ligne 41, README de la 16, `q-amorce-trixie.md`, note datée
   de `c45-predictions.md`, `estimation.md`, `chrono.tsv`) ; `make reuse`, contrôle des secrets, commit.
2. **Effacer seulement** : étape `effacer` et consignation. Le rejeu reste sur l'amorce pour OpenPGP, interdit après le 09/12.

Prédictions pour l'option 1 :

| N° | Mesure | Prédiction | Confiance |
|---|---|---|---|
| S-1 | `effacer` : R-9 | `~/.cache/supply-chain-poc/16/openpgp` absent, 1 OK, 0 KO | haute |
| S-2 | `rejeu-bloc.sh` du dépôt après insertion : sha256 | égal à celui de la copie lu par `sed` dans `openpgp-repetition-mesure.log` (`781f326d…`) | haute |
| S-3 | diff avec HEAD : lignes retirées, ajoutées ; `bash -n` ; `shellcheck` | « 0 7 » ; code 0 ; code 0, aucune ligne | haute |

### Seconde réponse et application

« Appliquer (Reco.) », verbatim ; question posée à 2026-12-06T23:07:46Z, réponse reçue à 23:07:55Z.

- **S-1** : étape `effacer` jouée à 23:08:00Z ([`openpgp-repetition-effacer.log`](openpgp-repetition-effacer.log)) : dossier de
  travail absent, 1 OK, 0 KO.
- **S-2** : `openpgp-inserer.py` appliqué à `07d-deb-go126/rejeu-bloc.sh` ; sha256 égal à celui de la copie mesurée
  (`781f326d…`, lu par `sed` dans `openpgp-repetition-mesure.log`).
- **S-3** : diff avec HEAD « 0 7 » ; `bash -n` code 0 ; `shellcheck` code 0, aucune ligne.

**Lu, sans changement** (après le second commit, sur relecture du conseiller) : `lien-go-4.py`, qui relit le journal de
`signer` dans le rejeu, n'y lit que la ligne `outils : ` (ligne 48), écrite par la phase de signature dans la racine de la 09 ;
elle est égale dans `openpgp-repetition.log` et dans `openpgp-go-4-signer.log` de la 07d. Ni `lien-go-4.py` ni `signes-go-4.sh`
ne citent `7378260c`, `37fb86c2`, `3.0.4` ou la ligne `outils (amorce)`.

**Écart de méthode** : la comparaison des journaux entiers, la mesure de `dpkg-query` et les contrôles S-2 et S-3 ont été joués en
ligne, sans script commité ni journal propre. Leurs résultats sont recopiés ici ; tout se rejoue depuis git (journaux commités,
`openpgp-inserer.py`) et la couche de la graine gardée par G1. La seconde question disait « hors dates et octets de signature » :
la règle appliquée normalise aussi empreintes, tailles et chemins (voir « Lectures après coup »).

**État** : le rejeu de zéro vérifie le dépôt apt signé dans la racine de la 09, puis dans la couche racine de la graine, et ne
tire plus l'amorce pour OpenPGP. Non mesuré : `signer` avec la clé du PoC dans la graine, qui ne sera joué que par un rejeu réel.

## Temps

Trois segments, les pauses entre questions et réponses étant exclues : de 22:36:39Z à 22:55:22Z (18 min 43 s), de 22:55:40Z à
23:07:46Z (12 min 6 s), puis de 23:07:55Z à 23:08:42Z, fin de la consignation (0 min 47 s). Soit **31 min 36 s** pour OpenPGP. Cumul du
chantier : **5 h 56 min 5 s**, pour un seuil de 44 h.
