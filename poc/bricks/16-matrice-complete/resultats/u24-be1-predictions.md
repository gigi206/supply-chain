# Brique 16, Ubuntu 24.04 : BE1, moitié chroot du banc d'égalité (prédictions)

Écrit à sec le 11/12 après « Continue » (18:13:26Z, journal de la session) ; rien n'est lancé. Aucune commande réseau, aucun `kubectl`, aucune action sur une VM n'a servi à l'écrire. Les lectures sont locales : les deux scripts mmdebstrap, leurs crochets, les journaux et les listes déjà commités.

## Objet (dessin, `u24-dessin.md`)

Bâtir le chroot noble avec les mêmes `.deb`, une fois par le mmdebstrap 1.4.3 de l'image (celui que la tâche T emploiera) et une fois par un mmdebstrap 1.5.7 (celui de la VM de rejeu). On compare ensuite les deux résultats. BE1 vient avant la signature de T ; BE2, la moitié deb, viendra au banc de D.

## Lectures faites avant d'écrire (hors ligne)

### Origine du mmdebstrap 1.5.7 : écart au dessin

- **La graine n'est plus en cache.** Le chemin que lit `d12-l1.sh` (`08/telechargements/oci/graines/…/sbuild-debian13`) est absent, et aucune couche `999a0ae4` n'est trouvée sous `~/.cache/supply-chain-poc`. Elle y était le 07/12 : `d12-l1b.log` (12:16:12Z) relit la couche `999a0ae4` à ce chemin. La racine de S1 (`08/travail/s1-06/racine.tar`) est absente aussi. **Cause non établie** ; `d12-l1.sh` et `d12-l1b.sh` ne sont plus rejouables tels quels.
- **Seul 1.5.7 local** : le chroot lintian de la 06 (`06/lintian/chroot`, 468 Mo). Il est fait de la racine de S1 et de lintian (`lintian.sh`), et des scripts de la 07d écrivent dans son `/tmp`. Il porte :
  - mmdebstrap `1.5.7-1+deb13u1`, script `/usr/bin/mmdebstrap` dont le md5 égale celui de `mmdebstrap.md5sums` (`b702f80b…`) ;
  - apt `3.0.3`, dpkg `1.22.22`, tar `1.35+dfsg-3.1`, perl-base `5.40.1-6+deb13u1` ;
  - vérificateur d'apt : `sqv` `1.3.0-3+b2` est installé (avec gnupg `2.4.7-21+deb13u1`) ; apt 3.0 l'emploie de préférence à `gpgv`.
- **Même paquet, lu dans git seulement** : le `.deb` `mmdebstrap_1.5.7-1+deb13u1_all.deb` de sha256 `df731ee9…` est cité par S1 (`s1-racine.log`), par les pipelines de la graine et de bookworm (`builder-sbuild.signee.yaml`) et par l'installation dans la VM à la 06 (`s6b-installer.log`). Rien ne prouve que la VM actuelle porte encore ce paquet : `d12-rv-chroot.log` (ligne 7) ne donne que « mmdebstrap 1.5.7 ; apt 3.0.4 ».
- **Écarts du substitut** : apt 3.0.3 au lieu de 3.0.4 dans la VM ; lintian et ses dépendances en plus.

### Ce que change la version : lu, non mesuré

Le diff des deux scripts compte 2 024 lignes (`<` et `>`) ; seule la fonction `create_v5_uuid` est nouvelle (format ext4). Points qui touchent le tar du chroot :

1. **En-têtes des entrées `./dev`, différents par construction.** Avec `--format=tar`, mmdebstrap écrit lui-même 15 entrées `./dev` (même liste, mêmes modes, mêmes numéros dans les deux versions), puis la sortie de `tar` (`print $devtar` avant `system('tar', …)`). Le champ magique diffère :
   - 1.4.3 : `"ustar  "` (forme GNU, ligne 5900 du script) ;
   - 1.5.7 : `"ustar"` suivi de la version `"00"` (forme POSIX, ligne 7090).

   Sous Linux, 1.5.7 n'ajoute aucun bloc de contenu (les blocs `x` ne servent qu'à Hurd). Le préfixe fait donc 15 × 512 = 7 680 octets des deux côtés, et **les deux tars diffèrent au moins par ce préfixe**. La voie 1 du dessin (outils de la VM tels quels, égalité au bit près de la couche du chroot) ne peut pas tenir pour noble. Le précédent bookworm n'en disait rien, car les deux côtés y étaient en 1.5.7.
2. **debconf** : 1.5.7 pose `/etc/apt/apt.conf.d/99debconf` (`#clear DPkg::Pre-Install-Pkgs`), qui coupe `dpkg-preconfigure` pendant l'installation, puis l'efface au nettoyage ; 1.4.3 ne le fait pas. Un écart sous `var/cache/debconf/` est possible.
3. **Options de `tar`** (les deux blocs `@taropts` lus en entier) : mêmes options (`--sort=name`, `--mtime`, `--clamp-mtime`, `--numeric-owner`, `--one-file-system`, `--format=pax`, atime et ctime retirés, `--exclude=./lost+found`, `--exclude=./dev`, `--xattrs` pour le format tar). 1.5.7 ajoute `--exclude=./servers` et `--exclude=./servers/*` (Hurd), sans effet attendu : un chroot noble n'a pas de `/servers`. En mode root, c'est le `tar` de l'environnement de mmdebstrap qui écrit : `1.35+dfsg-3ubuntu0.4` côté image, `1.35+dfsg-3.1` côté 1.5.7 (même version amont, correctifs de paquet non comparés).
4. **Nettoyage** : `machine-id` vidé dans les deux (1.5.7 permet seulement de l'éviter) ; `/dev` retiré pareil.
5. **Crochets** : `file-mirror-automount` ne diffère que par le texte d'un avertissement. `setup_mounts` ajoute `mount --make-rprivate /` en 1.5.7.
6. **`/usr` fusionné** : même règle dans la documentation intégrée des deux versions (selon les paquets installés). Le résultat réel n'est pas connu.

### Trousseau côté 1.5.7

Une racine trixie ne connaît pas la clé d'archive d'Ubuntu, donc son apt refuserait l'`InRelease` de noble. On ne met pas `trusted=yes`. L'option `--keyring=<dossier>` de mmdebstrap (documentation intégrée de 1.5.7) ne sert qu'à l'apt que mmdebstrap lance, sans rien écrire dans le chroot. On lui passe une copie de `etc/apt/trusted.gpg.d/` de l'image (deux membres en I6 : `ubuntu-keyring-2012-cdimage.gpg` et `ubuntu-keyring-2018-archive.gpg`). Leurs empreintes sont relues : elles doivent être parmi celles de I6 (`790BC727…`, `843938DF…`, `F6ECB376…`) et contenir `F6ECB376…`, le signataire des deux `InRelease` (U3 du relevé). I6 ne donne pas le compte de ce seul dossier : il est mesuré, non prédit. Côté 1.4.3, la commande reste celle de T (trousseau de l'image par défaut).

### `.deb` manquants

Le chroot compte 132 paquets (104 517 806 octets, tous sous `pool/main`). Une commande ad hoc en trouve 10 dans les caches `16/u24-l1/paquets` et `16/u24-node-n3` : il en manque **122, soit 91 857 784 octets**. Le script recalcule ces nombres avant toute requête.

## Forme proposée (A)

Trois étapes, une par appel, sous `~/.cache/supply-chain-poc/16/u24-be1/` :

- **`simulation`**, sans réseau, avant tout téléchargement : dans une copie neuve de `06/lintian/chroot`, `mmdebstrap --simulate` 1.5.7 (`--variant=buildd`, `--keyring`, sans les crochets, comme les simulations de L1), sur les index de L1 (miroir de `16/u24-l1`, sans `.deb`). Elle éprouve le trousseau et `sqv`, et donne la liste que résout apt 3.0.3. Avec un miroir réduit aux 132 `.deb`, une résolution différente ferait échouer mmdebstrap au lieu de donner une liste différente : la simulation est donc le seul endroit où cet écart se lit. **Si cette liste diffère de `chroot-noble.txt`, on s'arrête là** : c'est déjà une réponse (voir la lecture des issues), et rien n'est téléchargé.
- **`reseau`** : téléchargement des `.deb` manquants de `chroot-noble.txt` depuis `https://snapshot.ubuntu.com/ubuntu/20261210T000000Z/`, seul hôte admis, `curl -q` sans `-L` (une redirection vers le même hôte suivie une fois, comme en L1). Plafond vérifié avant toute requête : 130 fichiers et 100 000 000 octets.
- **`local`**, sans réseau (`unshare -n`, interfaces : `lo`) :
  1. **Entrées** : les 132 `.deb` revérifiés (sha256 et taille de la liste), puis un miroir `file://` d'un seul arbre (`InRelease`, `Packages.xz` et `by-hash` de L1 pour `noble` et `noble-security`, `main` et `universe`, avec les 132 `.deb` sous `pool/main`).
  2. **Côté 1.4.3, deux fois (témoin)** : une racine neuve extraite de la couche `245c91b0…` de l'image, l'amorce installée hors ligne par la commande de `construire-builder`, puis mmdebstrap réel. On garde la forme de la tâche bookworm : `--mode=root --variant=buildd --format=tar`, crochet `file-mirror-automount`, crochets de la tâche (`hostname`, `resolv.conf`, `sources.list` final, `rmdir` des points de montage). Les sources sont les deux lignes de L1, avec `SOURCE_DATE_EPOCH=1796860800` (T = 2026-12-10T00:00:00Z).
  3. **Côté 1.5.7, une fois** : une copie neuve de `06/lintian/chroot`, jamais le dossier d'origine, puis la même commande avec `--keyring` en plus.
  4. **Mesures** : codes, `dpkg/status` de chaque chroot lu dans le tar, état de `/usr`, sha256 des tars entiers puis sans le préfixe `./dev`, diff entrée par entrée (nom, type, mode, propriétaire, mtime, contenu), classé.
  5. Les racines de travail sont effacées à toute sortie. Les trois tars sont gardés dans le cache pour le diagnostic, jusqu'à BE2.

Lancement par `unshare --map-auto --map-root-user -n -m -p --fork`, puis `chroot` ; mmdebstrap tourne en `--mode=root` dans l'espace de noms. Sans `mknod` dans cet espace, mmdebstrap monte `/dev` par liaison (`havemknod`). Le pod privilégié de T et la VM, eux, ont `mknod`.

## Prédictions

| N° | Étape | Prédiction |
|---|---|---|
| S1 | simulation | Code 0 ; trousseau accepté par `sqv` (aucune ligne `NO_PUBKEY` ni refus de signature) ; aucune requête http(s) ; interfaces : `lo` |
| S2 | simulation | Liste simulée par 1.5.7 et apt 3.0.3 (lignes `Inst`, noms uniques) égale à `chroot-noble.txt`, 132 paquets. Confiance moyenne |
| S3 | simulation | Compte hors ligne des `.deb` absents des caches : 122 fichiers, 91 857 784 octets (ce que nomme l'accord). Un autre compte bloque le téléchargement |
| R1 | reseau | 122 requêtes en 200 depuis `snapshot.ubuntu.com` seul, 91 857 784 octets, `.deb` conformes à la liste (taille et sha256) |
| E1 | local | 132 `.deb` revérifiés ; trousseau copié : empreintes parmi celles de I6, `F6ECB376…` présent |
| F1 | local | mmdebstrap 1.4.3 réel en `--mode=root` dans l'espace de noms : code 0, deux fois. **Jamais mesuré sous cette forme dans la 16** (seulement `--simulate`) ; confiance moyenne. Un échec d'un côté n'arrête pas les autres, mais les mesures L1 à X4 ne se font que si les trois tars existent |
| F2 | local | mmdebstrap 1.5.7, même forme, vérificateur `sqv` : code 0 ; même réserve |
| A1 | local | Aucune ligne `Get`, `Hit`, `Ign` ou `Err` en http(s) ; interfaces : `lo` |
| L1 | local | `dpkg/status` de chaque chroot (paquets `install ok installed`, nom, version, architecture) égal à `chroot-noble.txt`, 132 lignes, les trois fois. C'est le témoin réel qui manquait à L1. Côté 1.5.7, S2 l'aura déjà montré pour la résolution |
| U1 | local | `/usr` : même état des trois côtés. Fusionné ou non : pas de prédiction, seulement une mesure (`bin`, `sbin`, `lib`, `lib64` en lien ou non) |
| W1 | local | **Témoin** : les deux tars 1.4.3 ont le même sha256. Sans cette égalité, aucun écart entre versions ne s'attribue à la version |
| X1 | local | **Bits** : sha256 du tar 1.4.3 ≠ sha256 du tar 1.5.7 (lu, voir plus haut) |
| X2 | local | Le préfixe fait 7 680 octets des deux côtés et ne diffère que dans le champ magique, la version et la somme de contrôle des 15 en-têtes |
| X3 | local | **Sans ce préfixe**, les deux restes sont égaux. Confiance faible : un écart sous `var/cache/debconf/` est le premier candidat (point 2), les correctifs de paquet de `tar` le second (point 3) |
| X4 | local | Si X3 échoue : diff par entrée, classé (debconf, journaux, autres). Aucun écart dans les fichiers des paquets eux-mêmes (`usr/`) |
| N1 | les deux | Aucun fichier écrit sous `16/` hors de `16/u24-be1` et du journal brut ; aucun chemin neuf dans le dépôt hors du journal |

## Lecture des issues, écrite d'avance

- **Listes égales, reste égal sans le préfixe** : l'écart est confiné aux en-têtes `./dev`. Une comparaison qui les écarte (ou un levier de recette, ci-dessous) rendrait la voie 1 possible pour le chroot, sur ce substitut de la VM.
- **Listes égales, autre écart** : la voie 3 (politique qui lie par la liste) reste ouverte, la voie 1 non.
- **Listes différentes** (lues en S2, ou en L1 du banc) : même la voie 3 tombe avec les outils de la VM ; reste la voie 2 (1.4.3 dans la VM).
- Dans tous les cas, BE1 ne dit rien du deb (BE2).

## Levier à lire avant T, hors de BE1

La tâche noble n'est pas encore signée : sa recette reste libre. `--skip=output/dev` (ou `output/mknod`) des deux côtés ôterait peut-être les en-têtes écrits à la main. Avant de le proposer, il faut lire ce que fait alors `run_cleanup` et si sbuild 0.85.7 a besoin des entrées `./dev` du tar. **Ce banc ne peut pas le trancher** : le chemin dépend de `mknod`, absent ici, présent dans le pod et dans la VM.

## Ordre des questions : écart au dessin

Le dessin dit : « La question des voies ne sera posée qu'après ce banc, et seulement si la voie 1 échoue. » La voie 1 au bit près échoue déjà à la lecture. La question des voies sera donc posée après BE1, quand on connaîtra le confinement de l'écart et l'égalité des listes, et non maintenant : leurs prix en dépendent.

## Limites

- Ce banc n'est ni Kata ni la VM : pas de `mknod`, espace de noms utilisateur, mmdebstrap 1.5.7 pris dans un substitut (apt 3.0.3 et lintian en plus).
- On compare le tar intérieur du chroot, sans Go, comme le RV de bookworm (`d12-rv-chroot.log`, lignes 104 et 105). La couche du dessin est un tar de ce tar, aux options fixes : son égalité suit celle du tar intérieur, mais sa seule différence ne se lit pas dans la couche.
- Le cache `16/u24-be1/` contient des données de tiers (`.deb`, `dpkg/status` avec `Maintainer:`) : hors de git, et ajouté à la liste d'avant-poussée.

## Effets et commandes (forme A)

- **Réseau** : `snapshot.ubuntu.com` seul, 122 requêtes au plus (plafond 130), étape `reseau` seulement, une seule fois : **aucune reprise réseau** sans nouvel accord.
- **Reprises** : si une étape locale (`simulation` ou `local`) échoue par un défaut du script, on corrige, on commite, on fait relire, puis on la relance. Le journal du premier passage est gardé (`-passage1.log`). Pour `local`, la reprise exige d'effacer `16/u24-be1/tars` et `16/u24-be1/miroir`, annoncé avant (`find` sur chemin littéral).
- **`reseau`** : un seul code autre que 200 arrête les requêtes suivantes. Une reprise demanderait un nouvel accord et une retouche du script (la garde refuse un second passage) : elle ne se fait pas sous cet accord.
- **Écritures** : `~/.cache/supply-chain-poc/16/u24-be1/` (paquets, miroir, trousseau copié, trois tars, sorties). Taille d'un tar : environ 440 Mo, **extrapolée** du chroot bookworm (439 498 240 octets, `d12-rv-chroot.log` ligne 104), non mesurée) ; journaux `resultats/u24-be1-reseau.log` et `resultats/u24-be1-local.log`.
- **Rien** dans le cluster, dans Zot ni dans une VM ; aucun sudo, aucune installation sur l'hôte. `06/lintian/chroot` n'est que lu (copié).
- **Commandes** : `curl -q`, `sha256sum`, `tar`, `dpkg-deb`, `unshare`, `chroot`, `apt-get` et `mmdebstrap` dans les racines, `python3 -I` pour lire les tars et les classer, `find … -delete` sur des chemins littéraux.

## Budget

Borne calendaire de la 16 : 164,3 h à 18:21:06Z (depuis 2026-12-04T22:00:45Z), pour 160 h estimées ; le seuil des 2× (320 h) n'est pas atteint.

## Question de forme (à poser)

| Option | Contenu | Prix |
|---|---|---|
| **A (Reco.)** | 1.5.7 = copie locale du chroot lintian de la 06 ; `.deb` téléchargés par l'hôte depuis `snapshot.ubuntu.com` seul ; script écrit après l'accord, commité, relu, puis `simulation`, `reseau` (si S2 tient) et `local` lancés, reprises locales comprises | Substitut : apt 3.0.3, lintian en plus ; 91,9 Mo téléchargés |
| B | 1.5.7 = la graine relue dans le vrai Zot (`plateforme/graines/sbuild-debian13`, lecture réseau nommée), `.deb` comme A | Graine exacte (apt 3.0.3 aussi), mais une lecture du vrai Zot et l'extraction de sa couche racine en plus |

La VM (apt 3.0.4) serait le témoin le plus fidèle, mais exige de la démarrer et d'y copier le miroir : elle n'est pas proposée pour BE1. Le RV la mesurera.

## Accord

Question posée le 11/12 à 18:26:24Z, réponse à 18:58:07Z (journal de la session) : « **Autoriser A (Reco.)** », verbatim. Elle couvre :
- le script écrit après l'accord, commité, relu, puis lancé : `simulation`, `reseau` si S2 tient, puis `local` ;
- les reprises locales après correction du script (commit et relecture avant chaque reprise, journal du passage gardé) ;
- **aucune reprise réseau** sans nouvel accord.

Elle ne couvre ni la question des voies, ni le levier `--skip=output/dev`, ni rien dans le cluster, Zot ou une VM.

## Résultat

Script `4d47bfb3…` (commit `31975fe0`, relu sur `d61c6304`, retouches non relues), outils `c67bc11d…`. Trois étapes en arrière-plan, toutes à 0 écart :

| Étape | Journal | Heures (UTC) | Cas |
|---|---|---|---|
| `simulation` | [u24-be1-simulation.log](u24-be1-simulation.log) | 19:08:54Z – 19:09:00Z | 16, 0 écart |
| `reseau` | [u24-be1-reseau.log](u24-be1-reseau.log) | 19:09:11Z – 19:10:10Z | 4, 0 écart |
| `local` | [u24-be1-local.log](u24-be1-local.log) | 19:10:18Z – 19:11:32Z | 51, 0 écart |

**Toutes les prédictions tiennent**, X3 compris (confiance faible) :
- **S1 à S3** : trousseau accepté par `sqv` ; la liste résolue par mmdebstrap 1.5.7 et apt 3.0.3 égale les 132 paquets ; 122 `.deb` à télécharger, 91 857 784 octets.
- **E1** : `etc/apt/trusted.gpg.d/` porte deux clés, `843938DF…` et `F6ECB376…` (la troisième de I6, `790BC727…`, est dans `usr/share/keyrings/`).
- **R1** : 122 requêtes en 200 vers `snapshot.ubuntu.com` seul, `.deb` conformes.
- **F1, F2** : mmdebstrap réel en `--mode=root` dans l'espace de noms : code 0 trois fois, aucune ligne http(s), aucun avertissement « unsandboxed ». 1.5.7 avertit `mount --make-rprivate / failed` (espace de noms), sans effet mesuré.
- **L1** : `dpkg/status` égal à `chroot-noble.txt` dans les trois tars. C'est le témoin réel qui manquait à L1.
- **U1** : **`/usr` fusionné** dans les trois (`bin`, `sbin`, `lib`, `lib64` en liens vers `usr/`). Le « non déterminé » de L1 est levé pour ce banc. La cause n'est pas lue : `usrmerge` et `usr-is-merged` sont absents des index (L1), et la fusion n'est attribuée ni à mmdebstrap ni à un paquet.
- **W1** : a1 = a2, sha256 `bf53d4f0…` : deux bâtis 1.4.3 consécutifs égaux, sur le même hôte.
- **X1, X2** : a1 (`bf53d4f0…`) et b (`c2d2262d…`) diffèrent ; les deux tars font 386 055 680 octets. Le préfixe compte 15 entrées `./dev` aux mêmes noms ; seuls 68 octets diffèrent, tous dans la somme, le champ magique et la version (`ustar  \0` contre `ustar\0` + `00`).
- **X3** : **sans les 7 680 octets du préfixe, les deux restes sont égaux** (`d14dc312…`).
- **X4** : 10 318 entrées de chaque côté, aucune différente (mtime exacts et en-têtes pax compris). L'écart debconf prédit possible n'existe pas.

**Lecture, écrite d'avance** : listes égales, reste égal sans le préfixe. L'écart entre 1.4.3 et 1.5.7 est **confiné aux en-têtes `./dev`** que mmdebstrap écrit lui-même. Une comparaison qui les écarte, ou un levier de recette, rendrait la voie 1 possible pour le chroot, sur ce substitut de la VM. **Écarter le préfixe est un changement de politique** : celle de Debian 12 exige l'égalité de la couche du chroot. Le levier de recette, lui, toucherait T avant sa signature et le script du rejeu. BE1 ne dit rien du deb (BE2).

**Ce qui n'est pas mesuré** :
- la VM elle-même (apt 3.0.4, `mknod` présent) et le pod de T (privilégié, `mknod` présent) ;
- le levier `--skip=output/dev` ;
- la couche du chroot (tar de ce tar) et Go amont, absents du banc.

**Écart à la prédiction de taille** : environ 440 Mo extrapolés, 386 055 680 octets mesurés.

**Effets laissés** : `~/.cache/supply-chain-poc/16/u24-be1/` (132 `.deb`, miroir, trousseau copié, trois tars, sorties ; 1 584 441 820 octets à 19:14Z), données de tiers hors de git, gardé jusqu'à BE2. Racines de travail effacées (N1). `06/lintian/chroot` inchangé, relu après coup : aucun fichier plus récent que 19:08:54Z, son `tmp/` ne porte que `s1` et `s2`. Place libre de `/home` : 223 Go vers 18:2xZ, 196 Go à 19:10Z (avant `local`), 188 Go à 19:14Z ; la baisse avant `local` dépasse ce que le banc avait écrit (environ 92 Mo) et **n'est pas attribuée**.

**Suite** : la question des voies, à préparer à sec, avec la lecture du levier `--skip=output/dev` avant T.

## Relectures

- Le conseiller a relu l'orientation deux fois avant l'écriture (forme du banc, puis pivot sur les en-têtes `./dev`), puis le texte après `a43f0ba0`.
- Script relu sur `d61c6304` (avant tout lancement). Retouches faites ensuite, **non relues** : mode 755 des deux racines (la couche n'a pas d'entrée `./`, `mktemp` donne 0700), `arret` sur la copie du trousseau, compte S3 hors ligne, versions de `tar`, d'apt et uid de `_apt` journalisés, compte des avertissements « unsandboxed », premier octet différent des restes, `mtime` exact et en-tête pax `mtime` dans le diff, ligne « bilan : banc complet », textes de S3, F1 et des reprises.
- Retouches des prédictions faites avant l'accord, **non relues** : étape `simulation` et S1, S2 ; `sqv` ; blocs `@taropts` entiers (point 3) ; trousseau (E1) ; présence de la graine le 07/12 ; heure du « Continue » ; taille extrapolée ; reprises et libellé de A.
- Consignation du résultat (cette section, docs/03 ligne 41, README) relue par le conseiller après `205279bf` ; retouches suivantes (cause de `/usr`, « deux bâtis consécutifs », changement de politique, effets laissés mesurés) **non relues**.
