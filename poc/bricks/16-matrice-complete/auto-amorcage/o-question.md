# Chantier d'auto-amorçage, O : second vérificateur OpenPGP, question avant la cascade

Écrit le 05/12/2026, à partir de 21:06:21Z (« continue » du propriétaire, heure lue dans le journal de la session), après V. **Préparation à sec** : lectures locales seulement (dépôt, graine gardée par G1, cache OCI de l'hôte, racine Debian de la 09 et dépôts signés archivés dans le cache de l'hôte). Aucune requête, ni Zot, ni pod, ni VM, ni clé, ni signature.

Le conseiller a relu ce cadrage deux fois :
- **avant l'écriture** : il a demandé la comparaison des binaires (`o-lectures-2.sh`), le relevé du rôle d'O2 et le contrôle des verdicts archivés ;
- **après `1a1cba1d`** : il a fait corriger un compte mal attribué et l'écart du journal, préciser la base du gain de l'option 1, et ajouter la lecture des réglages d'apt hors paquets (`o-lectures-4.sh`, `o-lectures-5.sh`). Cette dernière lecture fonde la recommandation.

## Ce que fait le second passage aujourd'hui

- **Où** : `o4.sh` (09), `openpgp-go.sh` et `openpgp-go-4.sh` (07d), et l'étape `openpgp_signer` du rejeu de zéro (`variante_openpgp` de [`rejeu-bloc.sh`](../../07d-deb-go126/rejeu-bloc.sh), lignes 491 à 534).
- **Chaîne** : le dépôt apt est signé dans la racine Debian 13 de la 09 (`09/o2/racine-debian13`, gpg 2.4.7). Il est ensuite vérifié **deux fois**, avec `Signed-By` : dans cette racine, puis dans l'amorce `7378260c…` **extraite à neuf**, sans réseau ([`openpgp-go-4.sh`](../../07d-deb-go126/openpgp-go-4.sh), lignes 25 et 26, 155 à 157).
- **Ce que le second passage apporte** : un Debian 13 vierge, sans l'état de l'environnement de signature, et un autre apt (3.0.4 contre 3.0.3). Le vérificateur est **sqv dans les deux cas**, même quand gpgv est présent (O4 de la 09, [README de la 09](../../09-openpgp-signing/README.md), ligne 293).
- **Interdit** : la réponse à la question 7 (« Passages seuls (Reco.) », 2026-12-05T12:04:12Z) nomme la vérification OpenPGP dans l'amorce. Après le 09/12, ces scripts ne peuvent plus tourner tels quels, ni l'étape `openpgp_signer` du rejeu, jusqu'à la fin de C.
- **Verdicts de référence** : le passage dans l'amorce est archivé cas par cas dans [`openpgp-go-4-signer.log`](../../07d-deb-go126/resultats/openpgp-go-4-signer.log), le 27/11 ([`o-lectures-4.log`](o-lectures-4.log)).
  - Le journal entier compte 63 OK et 0 KO.
  - La section de l'amorce, lignes 236 à 389, en compte **22 OK et 0 KO** : V1 à V8, et P5, refus nommant `/usr/bin/sqv`.
  - Les deux contrôles sur l'hôte des deb téléchargés dans l'amorce suivent, lignes 393 et 394.
  - **Aucun témoin n'est à jouer avant le 09/12**, contrairement à V0.

## Mesures (lectures locales)

Scripts, tous hôte seul :

| Script | Journal | Heure (05/12) |
|---|---|---|
| [`o-lectures.sh`](o-lectures.sh) | [journal](o-lectures.log) | 21:08:34Z |
| [`o-lectures-2.sh`](o-lectures-2.sh) | [journal](o-lectures-2.log) | 21:10:46Z |
| [`o-lectures-3.sh`](o-lectures-3.sh) | [journal](o-lectures-3.log) | 21:11:04Z |
| [`o-lectures-4.sh`](o-lectures-4.sh) | [journal](o-lectures-4.log) | 21:13:59Z |
| [`o-lectures-5.sh`](o-lectures-5.sh) | [journal](o-lectures-5.log) | 21:14:24Z |

La graine (couche racine `999a0ae4…`) est lue en flux, la racine de la 09 en place ; rien n'est extrait ni exécuté.

| | Graine `627a3614` | Amorce `7378260c` | Racine Debian de la 09 |
|---|---|---|---|
| apt, libapt-pkg7.0 | 3.0.3 | **3.0.4** | 3.0.3 |
| sqv | 1.3.0-3+b2 | 1.3.0-3+b2 | 1.3.0-3+b2 |
| gpgv | absent | absent | 2.4.7-21+deb13u1+b5 |
| gpg, gnupg | 2.4.7 | absents | 2.4.7 |
| `default-sequoia.config` | `eacdcdb5…` | `eacdcdb5…` | `eacdcdb5…` |
| `_apt` dans `etc/passwd` | 1 ligne | 1 ligne | 1 ligne |
| `etc/apt/apt.conf.d/` | 01autoremove, 70debconf | les mêmes + 4 fichiers `docker-*` | les mêmes + **99mmdebstrap** |

### Fichiers des paquets

Graine et racine de la 09 sont comparées fichier par fichier (`o-lectures-2.log`) :
- 105 paquets communs ; seul `gpgv` est dans la racine et pas dans la graine.
- **4 721 fichiers égaux et 1 écart apparent.** Cet écart, `usr/bin/perl5.40.1`, est un lien dur dans la couche de la graine : sa cible `usr/bin/perl` a le même sha256 que le fichier de la racine (`o-lectures-3.log`).
- Égaux en particulier : apt (191 fichiers), libapt-pkg7.0 (48), sqv (9), libc6, libnettle8t64, libhogweed6t64, libgmp10, libssl3t64, `usr/lib/apt/methods/sqv`, `gpgv`, `file` et `store`.

### Réglages d'apt hors des paquets

Fichiers de `etc/apt/` qu'aucun paquet ne possède (`o-lectures-4.log`) :
- **Graine** : `sources.list` seul.
- **Racine de la 09** : `sources.list`, au même sha256, et **`apt.conf.d/99mmdebstrap`**, qui porte `Acquire::Check-Valid-Until "false";`. Ce fichier est écrit par mmdebstrap à la construction de la racine, **à la demande du projet** : `o2.sh` passe `--aptopt='Acquire::Check-Valid-Until "false"'` à mmdebstrap (ligne 309) et `check-valid-until=no` à la source de l'instantané (lignes 291 et 312), puisque l'instantané est figé. Note ajoutée après la réponse, sur relecture du conseiller (après `747113ec`).
- Le passage dans la racine lit ce dossier : les options passées à apt ne changent ni ce réglage ni `Dir::Etc::Parts` ([`openpgp-interne-4.sh`](../../07d-deb-go126/openpgp-interne-4.sh), lignes 144 et 145). C'est **lu dans la configuration, effet non mesuré**.
- **Sans effet sur les verdicts d'aujourd'hui** : aucun des 28 `Release` et `InRelease` signés archivés (09 et 07d, dépôt et témoins) ne porte de champ `Valid-Until` (`o-lectures-5.log`). Il compterait pour un `Release` daté, ou pour un témoin d'expiration, qui n'existe pas aujourd'hui.

### Conséquences

Vérifier dans la graine, c'est **rejouer les mêmes binaires** que le passage dans la racine. Ce serait un **second environnement**, pas un second vérificateur. Ce qui le distingue de la racine :
- une extraction neuve, sans l'état de la signature ;
- **la configuration d'apt de Debian, sans `Check-Valid-Until "false"`** ;
- gpgv absent, ce qui ne change pas la méthode : apt emploie sqv ;
- l'assemblage : la graine a été bâtie dans le cluster par `construire-builder`, la racine sur l'hôte par `o2.sh`.

Aujourd'hui déjà, le sqv des deux passages a la même version et la même révision Debian (binaire de l'amorce non comparé). La seule diversité réelle est celle d'apt, 3.0.4 contre 3.0.3.

## Rôle de l'amorce absent de la ligne O et de la liste de la question 7

[`o2.sh`](../../09-openpgp-signing/o2.sh), lignes 282 à 306 : `debian_amorce` extrait l'amorce et y installe mmdebstrap depuis l'instantané. `debian_racine` bâtit ensuite la racine de signature `09/o2/racine-debian13`.
- **Génération 0 de la racine de signature** : elle est issue de l'amorce. C'est une limite écrite ici, non levée.
- Le rejeu de zéro ne la rebâtit pas : la variante de `rejeu-bloc.sh` ne remplace que `R`, `O4`, `ENTREE` et `here` (banc de la 09, contrôle A7). `RD` lit le cache de l'hôte.
- Après le 09/12, la rebâtir par `debian_amorce` tirerait l'amorce : c'est interdit. La graine contient mmdebstrap 1.5.7 et pourrait tenir ce rôle.
- **Ce point n'est pas tranché ici**, il est inscrit pour C. Il pourra faire l'objet d'une question séparée, tout comme le réglage `Check-Valid-Until` de cette racine.

## Question O : environnement du second passage de vérification

### 1. La graine remplace l'amorce (Recommandé)

Le second passage se fait dans la couche racine `999a0ae4…` de `sbuild-debian13@627a3614`, extraite à neuf. La couche du chroot n'est pas extraite.

- **Pourquoi elle est recommandée** : c'est le seul choix qui garde une vérification avec la configuration d'apt de Debian. Le passage dans la racine tourne avec `Check-Valid-Until "false"`. Le choix garde aussi la structure en deux passages, avec les mêmes témoins.
- **Gain** : l'écart consigné en O4, « apt de l'amorce contrôlé par le seul sha256 de sa couche » ([`o4-predictions.md`](../../09-openpgp-signing/resultats/o4-predictions.md), ligne 193), est levé **pour le chemin de vérification** (apt, sqv et leurs bibliothèques).
  - La base de ce gain : les fichiers de ces paquets sont égaux à ceux de la racine de la 09 (`o-lectures-2.log`), dont les 106 `.deb` ont été contrôlés contre un `Packages.xz` vérifié en O2 ([README de la 09](../../09-openpgp-signing/README.md), ligne 273).
  - En complément, V a montré que la graine se reconstruit au bit près. La limite de la génération 0, issue de l'amorce, reste.
- **Perte** : la diversité d'apt (3.0.4 contre 3.0.3). Les deux passages exécutent les mêmes binaires (mesuré plus haut).
- **Coûts en C, non mesurés** :
  - `couche()` exige une seule couche, et la graine en a deux ;
  - le chemin OCI change : `graines/…` au lieu de `amont/library/debian` ;
  - les fichiers `docker-*` d'apt sont absents de la graine ;
  - sont touchés `o4.sh`, `openpgp-go.sh`, `openpgp-go-4.sh`, `variante_openpgp` de `rejeu-bloc.sh` et le banc de la 09 du rejeu (contrôle A6, « 4 4 »).
- **Mesure en C** : une étape `repetition`, sous accord, puisque c'est une signature, même avec une clé jetable, sans la clé du PoC.

### 2. Un seul passage, dans la racine

Le second passage est retiré.

- **Gain** : le coût le plus bas en C : un passage retiré des scripts, aucune image de plus.
- **Perte** : la seule vérification resterait dans un apt réglé avec `Check-Valid-Until "false"`, sans effet aujourd'hui (aucun `Valid-Until` dans les dépôts du PoC). Il n'y aurait plus de vérification hors de l'environnement de signature. Les comptes des journaux changent (22 OK dans la section de l'amorce).

### 3. Garder l'amorce pour vérifier

- **Revient sur la réponse à la question 7** (« Passages seuls (Reco.) », 12:04:12Z), qui nomme la vérification OpenPGP dans l'amorce, et sur la règle « rien de « Risqué » ».
- Garde la diversité d'apt. Non recommandé.

La vraie diversité de vérificateurs (apt 2.x et gpgv, rpm-sequoia) est prévue au point 7 du [README de la 16](../README.md), ligne 57 : « avec les vérificateurs propres à chaque cible ». Elle est hors de ce chantier, quel que soit le choix.

## Portée de la réponse

La réponse ne vaut que la préparation à sec. Elle n'autorise ni modification des 07d et 09, ni signature, ni pod, ni écriture dans Zot. La mise en œuvre vient en C, avec ses propres prédictions et accords.

## Réponse du propriétaire

« Graine (Reco.) », verbatim, reçue à 2026-12-05T21:18:03Z (heure du résultat de la question dans le journal de la session, tronquée à la seconde). La question posée renvoyait à la mise en œuvre en C et rappelait la mesure (mêmes binaires d'apt et de sqv, `Check-Valid-Until` à « false » dans la racine seulement).

- **Retenu à sec** : après le 09/12, le second passage de vérification du dépôt apt signé se fera dans la couche racine `999a0ae4…` de `sbuild-debian13@627a3614`, extraite à neuf, à la place de l'amorce.
- **Ne vaut** ni modification des 07d et 09, ni signature, ni pod, ni écriture dans Zot. Les scripts touchés (`o4.sh`, `openpgp-go.sh`, `openpgp-go-4.sh`, `variante_openpgp` de `rejeu-bloc.sh`, banc de la 09 du rejeu) et la mesure par `repetition` (sous accord) passent en C.
- **Restent ouverts pour C** : le rôle d'O2 (racine de signature bâtie depuis l'amorce, génération 0) et le réglage `Check-Valid-Until` de cette racine, choix d'`o2.sh` pour lire l'instantané figé. Ils feront l'objet de questions séparées si besoin.
- **ADR 0003** ([ligne 121](../../../../docs/adr/0003-cles-signature.md)) : relu, **non modifié**. Il ne nomme pas l'amorce pour la vérification ; il dit que chaque image d'amorce ne sert qu'une fois, ce que le second passage dans l'amorce contredisait déjà (écart d'O4). Sa relecture est prévue en Z.
