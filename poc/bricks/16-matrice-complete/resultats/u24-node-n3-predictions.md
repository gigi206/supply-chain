# Brique 16, Ubuntu 24.04 : N3, archive de Node v26.15.0 et bibliothèques de noble (prédictions, à sec)

Écrit le 11/12/2026, à partir de 09:35:04Z (`date -u`), après « Ligne 26 (Reco.) » (réponse à 2026-12-11T08:36:04Z, [question](u24-node-ligne-question.md)). **À sec** : aucune requête, aucun lancement. Le script s'écrit **après** l'accord, puis il est commité, relu par le conseiller, recommité et lancé.

## Objet

Télécharger et vérifier l'archive `node-v26.15.0-linux-x64.tar.xz`, lire son contenu, puis mesurer si le binaire `node` trouve dans noble les bibliothèques et les versions de symboles qu'il exige. Enfin, lancer `build.mjs` et comparer `web/dist` à un témoin.

## Changement annoncé par rapport à la question de la ligne

La question de la ligne disait que N3 lirait les bibliothèques **sans réseau**, contre les index de noble du cache `16/u24`. **C'est insuffisant** : un index donne des versions de paquets (`libc6` 2.39-0ubuntu8.13), pas les versions de symboles fournies (`GLIBC_*`, `GLIBCXX_*`). Écrire une correspondance de mémoire serait une supposition. Aucune copie locale de ces bibliothèques de noble n'existe (recherche dans `~/.cache/supply-chain-poc`, le 11/12). N3 télécharge donc **trois paquets de noble** depuis un **second hôte**, `snapshot.ubuntu.com`, déjà employé par le relevé d'Ubuntu.

La même question citait la présence des bibliothèques « dans la liste du chroot de noble ». **Aucune liste n'existe** : L1 de noble n'est pas fait. Cette présence devient un critère de **L1** (erratum consigné dans [`u24-node-ligne-question.md`](u24-node-ligne-question.md)).

## Requêtes (étape `reseau`)

| # | URL | Taille attendue | Contrôle |
|---|---|---|---|
| R1 | `https://nodejs.org/dist/v26.15.0/node-v26.15.0-linux-x64.tar.xz` | 34 798 980 octets | sha256 = la ligne de `SHASUMS256.verifie` (texte vérifié par `gpgv` en N1, cache `16/u24-node/v26.15.0/`) |
| R2 | `https://snapshot.ubuntu.com/ubuntu/20261210T000000Z/pool/main/g/glibc/libc6_2.39-0ubuntu8.13_amd64.deb` | 3 265 412 | sha256 et taille de `noble-security/main/Packages` (index vérifié, cache `16/u24`) |
| R3 | `…/pool/main/g/gcc-14/libstdc++6_14.2.0-4ubuntu2~24.04.1_amd64.deb` | 792 064 | idem |
| R4 | `…/pool/main/g/gcc-14/libgcc-s1_14.2.0-4ubuntu2~24.04.1_amd64.deb` | 78 392 | idem |

- **Plafond** : 4 requêtes de premier rang, plus au plus une redirection vers **le même hôte** par requête (8 au plus). Hôtes : `nodejs.org` et `snapshot.ubuntu.com`, aucun autre.
- **Versions** : celles de `noble-security`, puisque le dessin retient les poches « noble + security » (réponse du 10/12, 21:38:22Z). Les sha256 et les tailles se **lisent dans l'index** au lancement, jamais recopiés à la main.
- **Pourquoi ces trois paquets** : ils sont nommés d'avance, sans dépendre des `NEEDED`, inconnus avant la lecture. **Règle** : si un `NEEDED` de `node` n'est fourni par aucun fichier de ces trois paquets, N3 s'arrête et pose une nouvelle question. Aucun quatrième téléchargement n'est fait dans ce jalon.
- **Arrêt** : 5xx, 000 ou taille fausse sur une requête : arrêt immédiat, rien n'est extrait. Pas de reprise sans nouvelle question.
- curl sans `-L`, `curl -q` en premier argument, sans identifiant.

## Étape `lecture` (locale, sans réseau)

1. **Vérification avant toute extraction** :
   - `gpgv` rejoué en local sur `SHASUMS256.txt.asc` du cache, trousseau de N1, `--homedir` et `--keyring` explicites ;
   - sha256 de l'archive comparé à la ligne lue dans le texte vérifié ;
   - **témoin négatif** : une copie de l'archive, un octet changé, dans un sous-dossier du jalon, passe par **la même fonction de comparaison** que l'archive ; le journal doit montrer son refus ;
   - **chaîne de l'index de noble** rejouée en local : `gpgv` de l'`InRelease` de `noble-security` du cache (trousseau d'Ubuntu de J2, `16/j2/u24-gnupg/cles.gpg`), sha256 de `Packages.xz` face à l'`InRelease`, puis `Packages` décompressé égal à celui du cache ; les sha256 et tailles des trois paquets se lisent dans ce `Packages`.
2. **Contenu** : `tar -tJf` (liste seulement ; le journal n'en garde que des comptes par dossier de premier et second niveau), puis extraction dans un dossier neuf.
3. **Liaison** : `readelf -h -l -d` de `bin/node` (type, interpréteur, `NEEDED`), puis `readelf -V` (versions requises).
4. **Bibliothèques de noble** : `dpkg-deb -x` des trois paquets (aucun script de mainteneur ne joue ; rien des changelogs ni des copyrights n'entre au journal), puis `readelf -V` de chaque bibliothèque fournie (versions définies). Comparaison par ensembles : chaque couple (bibliothèque, version) requis par `node` doit être défini par la bibliothèque de noble du même nom. Le chargeur de noble se **cherche dans l'arbre extrait** (nom `ld-linux-x86-64.so.2`), son chemin n'est pas écrit d'avance.
5. **Exécutions**, toutes par **chemin absolu**, hors `PATH` et hors mise, **sous `bwrap`** : système en lecture seule (`--ro-bind / /`), dossier personnel masqué en entier (`--tmpfs` sur `$HOME`, donc dépôt, clés ssh et dossiers de secrets invisibles), `/tmp` vide, seul le dossier du jalon en écriture (et, pour le témoin, le dossier de `node` 22.22.0 de mise en lecture seule), `--unshare-all` (aucun réseau, seule l'interface `lo`), `--die-with-parent`, environnement vidé. Essai à sec de ce confinement le 11/12 : écriture refusée hors du dossier d'essai, dossier de secrets vu vide, `/proc/net/dev` à la seule interface `lo` ; dossier d'essai effacé ensuite. *Note du 11/12 : cet essai à sec employait d'autres options que le script (`/` en lecture seule et un seul dossier de secrets masqué) ; le confinement **exact** du script (fonction `bw` extraite telle quelle) a été essayé au banc ([`u24-node-n3-banc.log`](u24-node-n3-banc.log), section « confinement »).*
   - `bin/node` est **copié seul** dans un dossier neuf (sans `lib/`, `npm` ni `corepack`) ; c'est cette copie qui sert à toutes les exécutions de la v26 ;
   - `node --version`, avec les bibliothèques de l'hôte ;
   - chargeur de noble `--library-path <bibliothèques de noble> --list <node>` : chemins résolus ;
   - `node --version` sous le chargeur et les bibliothèques de noble ;
   - `build.mjs`, trois fois, sur trois extractions neuves de la même source (voir plus bas).
6. **Témoin de `build.mjs`** : aucun `dist` de trixie n'est archivé. Le témoin est le `dist` produit par le `node` 22.22.0 de l'hôte (mise, `mise.toml` du dépôt), sur la même source. Source : `sample-app_1.0.0.orig.tar.gz` du cache `07d/deb-go-4/lintian/src/`, sha256 `d8f7d793…` (lu le 11/12 ; deux copies identiques). C'est la source du deb 1.0.0-4 de trixie. `web/build.mjs`, `web/src/index.html` et `web/src/README.md` y sont égaux à ceux du dépôt (sha256 comparés le 11/12).

## Prédictions

| # | Prédiction | Confiance |
|---|---|---|
| P1 | 4 requêtes en 200, deux hôtes exactement, aucune redirection non suivie | haute pour R1 ; **moyenne** pour R2 à R4 (aucun fichier de `pool/` encore lu sur cet hôte, qui a rendu des 5xx le 10/12) |
| P2 | `gpgv` rejoué : `VALIDSIG` de `5BE8A3F6C8A5C01D106C0AD820B1A390B168D356`, sans autre statut ; archive : 34 798 980 octets, sha256 égal à la ligne vérifiée ; témoin négatif : sommes différentes | haute |
| P3 | Chaîne de l'index rejouée : `VALIDSIG` de la clé d'Ubuntu, `Packages.xz` conforme à l'`InRelease`, `Packages` égal au cache. Les trois paquets ont la taille et le sha256 de cet index | haute |
| P4 | L'archive contient `bin/node` et `lib/node_modules/npm`. Pour `corepack`, aucune prédiction | moyenne pour npm |
| P5 | `bin/node` : ELF 64 bits x86-64, lié dynamiquement, interpréteur `/lib64/ld-linux-x86-64.so.2`. Chaque `NEEDED` est fourni par un des trois paquets | moyenne |
| P6 | Chaque version requise (`GLIBC_*`, `GLIBCXX_*`, `CXXABI_*`, `GCC_*`) est définie par la bibliothèque de noble correspondante | moyenne |
| P7 | `--list` sous le chargeur de noble : chaque bibliothèque résolue est dans le dossier des paquets de noble, aucune de l'hôte. `node --version` y répond `v26.15.0` | moyenne |
| P8 | `node --version` avec les bibliothèques de l'hôte : `v26.15.0` | haute |
| P9 | Les trois `web/dist` (v26 seule avec l'hôte, v26 seule sous noble, 22.22.0 de l'hôte) sont identiques : mêmes fichiers (`index.html`, `marked.umd.js`) et mêmes sha256. `bin/node` copié seul suffit : ni npm ni corepack. **Portée** : P9 n'établit pas l'égalité avec le `dist` de trixie ; ce témoin reste le binaire Go au banc de D | haute |
| P10 | Les exécutions n'écrivent que dans le dossier du jalon (par construction de `bwrap`, contrôlé par un fichier témoin hors du dossier, qui doit rester absent) ; journaux sans adresse ni chemin personnel | haute |

## Limites

- Le chargeur et les bibliothèques de noble tournent sur le **noyau de l'hôte**. P7 ne vaut pas exécution **dans le chroot** de noble, qui ne se voit qu'en T ou B. Un lancement par chargeur explicite n'est pas non plus un `exec` ordinaire : l'interpréteur inscrit dans le binaire n'est pas celui qui sert.
- **Critère de L1** : P6 et P7 ne valent que si le chroot de noble retient ces mêmes versions (`libc6` 2.39-0ubuntu8.13, `libstdc++6` et `libgcc-s1` 14.2.0-4ubuntu2~24.04.1). L1 le vérifiera.
- P6 compare des versions de symboles, pas un comportement.
- Exécuter `node` sous le chargeur de noble lit les bibliothèques par `--library-path`. Si une bibliothèque manquait, le chargeur pourrait la chercher sur l'hôte (`/etc/ld.so.cache`) : c'est ce que `--list` contrôle (P7).

## Effets laissés

- Dossier du jalon `~/.cache/supply-chain-poc/16/u24-node-n3/` : archive (35 Mo), trois paquets (4,1 Mo), extractions et trois copies de la source, **gardé jusqu'à N4**. Des données de tiers (changelogs, notices) y sont : hors git.
- **Exécutés sur l'hôte**, sous `bwrap` (sans réseau, dossier personnel masqué, écriture dans le seul dossier du jalon) : le `node` téléchargé (vérifié par signature), le chargeur `ld-linux-x86-64.so.2` de noble (vérifié par l'index signé) et le `node` 22.22.0 de mise.
- Aucun accès au cluster, aux VM ni à Zot.
- Journaux dans `resultats/` : `u24-node-n3-reseau.log` et `u24-node-n3-lecture.log`.
- Journal brut de chaque étape, `~/.cache/supply-chain-poc/16/u24-node-n3-brut-<étape>-<pid>.txt` (chemins personnels non filtrés), gardé hors git.
- Banc hors réseau (demandé par le conseiller après la question, **non nommé dans la question**) : dossier `~/.cache/supply-chain-poc/16/u24-node-n3-banc`, journal `resultats/u24-node-n3-banc.log`. Le dossier sera effacé après annonce, par chemin littéral.

## Script (écrit après l'accord)

- Deux étapes : `reseau` (garde `ACCORD`, le dossier du jalon ne doit pas exister) et `lecture` (locale, **rejouable sans réseau** après correction).
- La fonction `lire()` de N1 est reprise telle quelle (redirection vers le même hôte, `codes.tsv`, `hotes.txt`, arrêt sur 5xx ou 000).

## Si une prédiction tombe

| Cas | Suite |
|---|---|
| P2 ou P3 en écart | arrêt avant extraction ; rien n'est exécuté ; nouvelle question |
| P5 : `NEEDED` non fourni | arrêt après la lecture ; nouvelle question (quatrième paquet, autre ligne ou retrait de la cible) |
| P6 ou P7 en écart | consigné ; nouvelle question avant N4 (ligne 24 ou 22, avec un nouveau téléchargement nommé, ou retrait de la cible) |
| P9 en écart | consigné ; diff des fichiers lu avant toute suite |

## Temps et règle des 2×

Borne calendaire de la 16, lue dans le chrono : du 2026-12-04T22:00:45Z (première ligne) au 2026-12-11T09:35:04Z, soit **155,6 h**, nuits et pauses comprises : c'est un **majorant** du temps actif. Sur la base de 40 h par pw (convention de la session, [`q-base-options.md`](q-base-options.md), ligne 57), le seuil des 2× vaut **320 h** (8 pw). La borne dépassera l'estimation de 4 pw (160 h) vers 14:00:45Z le 11/12, par le seul calendrier : ce n'est pas un appui pour le budget. Le budget « dans la 16 » de Node amont reste proposé, non confirmé.

## Accord et budget

- « Lancer N3 (Reco.) », verbatim, réponse reçue à 2026-12-11T09:41:20Z (question posée à 09:38:53Z) : téléchargements, vérifications, `readelf`, exécutions sous `bwrap` et `build.mjs`. Un rejeu de `lecture` après correction est couvert ; un rejeu de `reseau` ne l'est pas.
- « Dans la 16 (Reco.) », verbatim, même réponse : le chantier Node amont (N1 à N5) entre dans le budget de la 16 ; la règle des 2× de la 16 s'applique.
- Script : [`u24-node-n3.sh`](../u24-node-n3.sh), écrit après l'accord.

## Résultat (passage 1)

Script `u24-node-n3.sh`, empreinte `35ffe392962156a6`, commit `67b8a16c`, relu par le conseiller sur ce commit et lancé tel quel. Étape `reseau` : 09:55:53Z à 09:55:59Z, code 0 ([journal](u24-node-n3-reseau.log)). Étape `lecture` : 09:56:07Z à 09:56:10Z, code 1, **arrêtée en P5** ([journal](u24-node-n3-lecture-passage1.log)).

| # | Résultat | Mesure |
|---|---|---|
| P1 | **tenue** | 4 requêtes en 200, hôtes `nodejs.org` et `snapshot.ubuntu.com`, aucune redirection |
| P2 | **tenue** | `gpgv` rejoué : `VALIDSIG` de `5BE8A3F6…B168D356` seul ; archive conforme (sha256 `8cca2e7a…`, 34 798 980 octets) ; témoin négatif (un octet inversé au milieu, taille inchangée) refusé par la même fonction |
| P3 | **tenue** | `InRelease` de `noble-security` : `VALIDSIG` de la clé d'Ubuntu seul ; `Packages.xz` conforme au texte vérifié ; trois paquets conformes à l'index |
| P4 | **tenue** | 5 829 entrées ; `bin/node`, `bin/npm`, `bin/npx`, `lib/node_modules/npm` (2 382 entrées), **aucun `corepack`**, `include/node` (3 428 entrées) |
| P5 | **non tenue** | ELF64, PIE, interpréteur `/lib64/ld-linux-x86-64.so.2` (contrôlés) ; 8 `NEEDED` : `libatomic.so.1`, `libdl.so.2`, `libm.so.6`, `libstdc++.so.6`, `libgcc_s.so.1`, `libpthread.so.0`, `libc.so.6`, `ld-linux-x86-64.so.2`. **`libatomic.so.1` n'est fourni par aucun des trois paquets** ; les 7 autres le sont |
| P6 à P10 | **non établies** | arrêt après P5, comme prévu : rien n'a été exécuté, ni `node`, ni le chargeur de noble, ni `build.mjs` |

**Lecture.** P5 prédisait que chaque `NEEDED` serait fourni par les trois paquets choisis d'avance ; il ne nommait aucune bibliothèque. L'échec vient donc de **ma liste de paquets**, pas d'une incompatibilité mesurée. `libatomic.so.1` serait fourni par le paquet `libatomic1` (source gcc-14) : c'est **déduit du nom**, l'index ne liste pas les fichiers ; ce sera vu à l'extraction. Dans l'index vérifié du cache : `libatomic1` 14.2.0-4ubuntu2~24.04.1 dans `noble-security` (10 466 octets), 14-20240412-0ubuntu1 dans `noble`, priorité `optional`.

**Dans le chroot de build** (lu en local, non mesuré pour noble) : l'index de noble porte une chaîne de dépendances `build-essential` → `gcc` → `gcc-13` → `gcc-13-x86-64-linux-gnu` → `libgcc-13-dev` → `libatomic1` (premier choix de chaque alternative) ; et `libatomic1` (12.2.0-14+deb12u1) figure dans le chroot **mesuré** de bookworm ([`chroot-bookworm.txt`](../debian12/chroot-bookworm.txt)). Que `libatomic1` entre dans le chroot de noble se mesurera en L1 ; aucun ajout au dessin n'est donc prévu à ce stade.

**Écarts au plan.**
- Le script n'extrait que `bin/node` de l'archive, alors que la section « lecture » annonçait l'extraction de l'archive ; le contenu est lu par la liste (`tar -tJf`).
- Le banc hors réseau et l'essai du confinement de `bwrap` (avec les options exactes du script, lancé sur `node` 22.22.0 et un shell) n'étaient **pas nommés dans la question** de lancement.
- Sous `bwrap`, le dossier personnel masqué montre deux entrées, `.cache` et `.local` : ce sont les parents des deux montages (dossier du passage, `node` de mise), qui ne contiennent que le chemin vers eux (lu le 11/12 dans le dossier du banc, avant son effacement).

**Effets laissés.** Cache `~/.cache/supply-chain-poc/16/u24-node-n3/` (archive, quatre paquets après le complément, passages `lecture.6u8Het` et `lecture.1QlyYy`), gardé jusqu'à N4. Quatre journaux bruts sous `16/` (`u24-node-n3-brut-reseau-*`, `-complement-*` et deux `-lecture-*`), hors git. Le dossier du banc est effacé (annoncé avant).

## Complément proposé : `libatomic1` (à sec, avant la question)

Écrit le 11/12/2026 après l'arrêt en P5. Le plan écartait un quatrième téléchargement dans ce jalon (section « Requêtes ») : il faut donc un **nouvel accord nommé**.

- **Requête R5** : un seul fichier de plus, `libatomic1` de `noble-security`, depuis `snapshot.ubuntu.com` à `20261210T000000Z`. Version, taille (10 466 octets) et sha256 se **lisent dans l'index vérifié** au lancement. Plafond : 1 requête, plus au plus une redirection vers le même hôte.
- **Script** : une étape **`complement`**, avec sa propre garde `ACCORD` (l'étape `reseau` ne se rejoue pas) ; `lecture` est ajustée à cinq requêtes et quatre paquets, et rejouée dans un passage neuf. Le journal `lecture` du passage 1 est renommé en `-passage1`. En même temps, deux faux « tenue » sont fermés : P6 sans aucun couple requis et P7 sans ligne résolue deviennent « non établie ».
- **Règle d'arrêt** inchangée : si un `NEEDED` reste non fourni par les quatre paquets, arrêt et nouvelle question.
- **Critère de L1** étendu : P6 et P7 ne vaudront que si le chroot de noble retient ces quatre versions (`libatomic1` 14.2.0-4ubuntu2~24.04.1 comprise).
- **Prédictions** pour le passage 2 : P5 tenue (8 `NEEDED` fournis par les quatre paquets) ; P6 à P10 comme écrites plus haut. Confiance moyenne pour P5 à P7.
- **Ordre** : script écrit après l'accord, banc hors réseau de `complement`, relecture du conseiller, puis lancement du commit relu.

## Accord du complément

« Ajouter libatomic1 (Reco.) », verbatim, réponse reçue à 2026-12-11T09:59:39Z (question posée à 09:58:46Z). Script retouché après l'accord (étape `complement`, `lecture` à cinq requêtes et quatre paquets, P6, P7 et P9 sans faux « tenue ») ; banc étendu (passage 3 : R5 de mauvaise taille).

## Résultat (passage 2, après le complément)

Script `c7c6b7c572bc093c`, commit `80c1b3dd`, relu par le conseiller sur ce commit et lancé tel quel. Étape `complement` : 10:04:45Z, code 0 ([journal](u24-node-n3-complement.log)) : R5 en 200, `libatomic1` 14.2.0-4ubuntu2~24.04.1, 10 466 octets. Étape `lecture` : 10:04:57Z à 10:05:01Z, code 0, 24 cas, 0 écart ([journal](u24-node-n3-lecture.log)). Les dix lignes `VERDICT` ont été lues.

| # | Résultat | Mesure |
|---|---|---|
| P1 | **tenue** | 5 requêtes en 200 (R1 à R4, puis R5), deux hôtes |
| P2 | **tenue** | comme au passage 1 (signature, somme, témoin négatif) |
| P3 | **tenue** | chaîne de l'index rejouée ; quatre paquets conformes |
| P4 | **tenue** | `bin/node` et npm présents, aucun `corepack` |
| P5 | **tenue** | les 8 `NEEDED` sont fournis par les quatre paquets ; `libatomic.so.1` et `libstdc++.so.6` sont des liens relatifs |
| P6 | **tenue** | 51 couples requis, **aucun manquant**. Plus hautes versions requises : `GLIBC_2.28` (libc), `GLIBCXX_3.4.21` (libstdc++), `GCC_4.2.0` (libgcc_s), `LIBATOMIC_1.0` ; noble définit jusqu'à `GLIBC_2.39`, `GLIBCXX_3.4.33`, `GCC_14.0.0`. (La colonne « plus haute définie » de `libatomic.so.1` est vide dans le journal : son préfixe `LIBATOMIC_` n'est pas dans le filtre d'affichage ; `def-libatomic.so.1.txt` du passage porte `LIBATOMIC_1.0`, `1.1` et `1.2`. Le compte des manquantes porte sur toutes les versions.) |
| P7 | **tenue** | sous le chargeur de noble (`usr/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2` du paquet `libc6`), les 8 bibliothèques sont résolues dans les paquets de noble, aucune de l'hôte, aucun « not found » ; `node --version` y répond `v26.15.0` |
| P8 | **tenue** | `v26.15.0` avec les bibliothèques de l'hôte |
| P9 | **tenue** | `bin/node` : 152 966 624 octets, sha256 `8d6c23efd53826dd23137d83c44b504c0909357067947bfc3245513ad42027c6` (lu dans le passage, hors journal) ; trois `dist` identiques (v26 seule avec l'hôte, v26 seule sous noble, 22.22.0 de l'hôte) : `index.html` `4edbd0c5…`, `marked.umd.js` `aced5612…` ; `bin/node` copié seul suffit |
| P10 | **tenue** | écriture témoin absente sur l'hôte (faite dans le tmpfs de `bwrap`, « vu » à l'intérieur) ; journal filtré |

**Ce que cela établit, et ce que cela n'établit pas.** Le binaire `node` v26.15.0 d'amont tourne avec le chargeur et les quatre bibliothèques de noble (`noble-security` à `20261210T000000Z`), et `build.mjs` y produit le même `dist` qu'avec Node 22. Ce n'est **pas** une exécution dans le chroot de noble (noyau de l'hôte, chargeur explicite) : elle se verra en T ou B. Le `dist` n'est pas comparé à celui de trixie (le témoin reste le binaire Go au banc de D).

## Faiblesses connues du banc (passage 3)

- `complement` tourne même après un arrêt de `reseau` (passage 2 du banc) : sa garde ne demande que `codes.tsv`. Sans effet ici : l'étape `reseau` réelle a fini sans écart.
- P1 ne compte que les codes HTTP : un fichier de mauvaise taille servi en 200 laisse P1 « tenue » (passage 3) ; la taille est contrôlée par l'étape réseau elle-même, puis la somme par P3.
- La règle de P7 (au moins autant de lignes résolues que de `NEEDED`) suppose que la ligne du chargeur sort avec « => » : vu sur le `node` 22.22.0 de l'hôte avec le chargeur de l'hôte, pas encore avec celui de noble.

## Critère de L1 (complété)

Le chroot de noble doit retenir les quatre versions mesurées ici : `libc6` 2.39-0ubuntu8.13, `libstdc++6`, `libgcc-s1` et `libatomic1` 14.2.0-4ubuntu2~24.04.1 ; la présence de `libatomic1` y est attendue par la chaîne `build-essential` → … → `libgcc-13-dev`, à mesurer.

## Relectures

- Approche relue par le conseiller **avant** l'écriture.
- Script relu après `06b41e1d`, `67b8a16c` (lancé : passage 1) et `80c1b3dd` (lancé : complément et passage 2). Résultats relus après `f131122e` et `49f4523a` ; retouches faites ensuite (sha256 de `bin/node`, définitions de `libatomic`, effets laissés, relectures) **non relues**.
- Prédictions relues **après** le commit `7e1e9f29`. Retouches faites ensuite : exécutions sous `bwrap` (essai à sec fait, dossier d'essai effacé après annonce), `bin/node` copié seul, P1 moyenne pour R2 à R4, chaîne de l'index de noble rejouée, chargeur cherché dans l'arbre, limite du chargeur explicite, critère de L1, témoin négatif par la fonction de comparaison, journaux en comptes, `lire()` de N1, portée de P9, borne de temps comme majorant.
- **Ces retouches ne sont pas relues** par le conseiller.
