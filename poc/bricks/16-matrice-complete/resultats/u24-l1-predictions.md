# Brique 16, Ubuntu 24.04, jalon L1 : listes de l'amorce, de la racine et du chroot (prédictions, à sec)

Écrit le 11/12/2026 à partir de 16:20:44Z (`date -u`), après le « continue » de 16:15:48Z (journal de la session). Ce « continue » ne vaut que la préparation à sec : **rien n'est lancé ni téléchargé**. Le script sera écrit après l'accord, commité, relu par le conseiller, recommité s'il est retouché, puis lancé.

Réponses appliquées : poches « noble + security » pour la racine et le chroot ([dessin](u24-dessin.md)) et pour l'amorce ; « xz-utils amorce » ([question de l'amorce](u24-amorce-question.md)). Modèle : [L1 de bookworm](d12-l1-predictions.md).

## Écart au dessin : mmdebstrap n'est pas dans l'image

Le dessin (ligne 78) prévoyait L1 « par simulation hors ligne dans la racine de l'image, sur les index du cache ». La question de l'amorce disait aussi « aucun nouveau téléchargement maintenant ». **Les deux supposaient un mmdebstrap que l'image n'a pas.**

Lu en local (cache de I et index du cache `16/u24`, à T = `20261210T000000Z`) :

- **Image** : apt et libapt-pkg6.0t64 2.8.4ubuntu0.1 (le maximum de `noble-security`), dpkg 1.22.6ubuntu6.6, perl-base 5.38.2-3.2ubuntu0.7, gpgv 2.4.4-2ubuntu17.6. **Ni mmdebstrap, ni perl (seul perl-base), ni python3.**
- **mmdebstrap 1.4.3-6** (`noble/universe`, 121 740 octets) : `Depends: apt (>= 2.3.14), python3 (>= 3.10), perl:any`. Ses `Recommends` ne sont pas pris : la tâche installe l'amorce avec `--no-install-recommends`.
- **Cache** : aucun `.deb` de mmdebstrap. Les seuls `.deb` de noble sont les quatre bibliothèques de N3 et `distro-info-data` (SA).

La simulation de la racine et du chroot exige mmdebstrap 1.4.3, donc l'amorce installée. D'où deux formes, et une question.

## Les deux formes

| Forme | Contenu | Prix |
|---|---|---|
| **A (recommandée)** | L'amorce est simulée hors ligne par l'apt de l'image. **Cette liste seule** est ensuite téléchargée depuis `snapshot.ubuntu.com` à T, puis installée pour de bon, hors ligne, dans la racine extraite de l'image, par la commande même de la tâche. Enfin, mmdebstrap 1.4.3 simule la racine et le chroot | Un téléchargement nommé, plafonné (40 fichiers et 40 000 000 octets au plus). C'est le même apt (2.8.4) et le même mmdebstrap que le passage réel. La satisfiabilité de l'amorce et la présence de `xz` sont **mesurées**, pas seulement simulées. Les `.deb` restent en cache pour BE1 et T |
| B | Sans réseau. L'amorce est simulée de même. La racine et le chroot sont simulés par le mmdebstrap 1.5.7 et l'apt 3.0.3 de la graine (couche `999a0ae4`, comme en L1 de bookworm) | Ce n'est pas le résolveur du passage réel : les listes de la racine et du chroot restent **provisoires** jusqu'à BE1 et B. L'installation de l'amorce et `xz` ne sont pas mesurés avant le pod d'essai de T |

## Autres lectures faites pour ces prédictions

- **Configuration d'apt de l'image** (couche `245c91b0`) : `ubuntu.sources` pointe vers `archive.ubuntu.com` et `security.ubuntu.com`, en HTTP. Les fichiers `docker-gzip-indexes`, `docker-clean`, `70debconf` et `docker-no-languages` sont présents. `dpkg.cfg.d/excludes` retire les pages de manuel et la documentation : le manuel de mmdebstrap ne sera pas lisible dans l'image.
- **`/usr` fusionné** : `usrmerge` et `usr-is-merged` sont absents des quatre index (`main` et `universe` de `noble` et `noble-security`). `init-system-helpers` 1.66ubuntu1 n'a pas de `Depends`. Il n'y a donc pas de choix de crochet, contrairement à bookworm. Ce que mmdebstrap 1.4.3 fait de `/usr` pour noble n'est pas lu ; aucun paquet n'en dépend, donc aucune liste.
- **`--include` de la racine**, versions lues dans l'index et non recopiées de bookworm : `sbuild=0.85.7`, `libsbuild-perl=0.85.7`, `mmdebstrap=1.4.3-6`, `uidmap=1:4.13+dfsg1-4ubuntu3`, `iproute2=6.1.0-1ubuntu6`. Aucune n'a de version dans `noble-security`. Les dépendances directes de `libsbuild-perl` (`libfilesys-df-perl`, `libmime-lite-perl`, `libexception-class-perl`, `libdpkg-perl`, `dpkg-dev`, `gnupg`, `apt-utils`) sont dans `main`. sbuild recommande `autopkgtest`, `debootstrap`, `schroot` et `uidmap` : ce que mmdebstrap 1.4.3 fait des `Recommends` n'est pas lu, la liste le montrera.
- **Index du miroir** : chaque `InRelease` liste `Packages`, `Packages.gz` et `Packages.xz` pour `main` et `universe`, et porte `Acquire-By-Hash: yes`. Le cache a `Packages` et `Packages.xz`, pas `Packages.gz`. Les tailles des quatre `Packages` du cache égalent celles de l'`InRelease` (par exemple 73 379 142 octets pour `noble/universe`) : les recherches sans résultat ci-dessus portent sur des index complets.
- **`tzdata`** : `libpython3.12-stdlib` (3.12.3-1ubuntu0.18 dans `noble-security`, que tirera `python3`) dépend de `tzdata`, et `tzdata` **n'est pas installé dans l'image**. Il entrera donc dans l'amorce, et son `postinst` passe par debconf. C'est nouveau : l'amorce de bookworm n'avait pas `tzdata`. La commande de la tâche ne règle ni `DEBIAN_FRONTEND` ni l'entrée standard.

## Étapes de la forme A

Trois étapes, chacune avec son journal. Aucune ne touche au cluster, à Zot, aux VM, ni à aucune signature. Pas de sudo.

### 1. `amorce` (locale, sans réseau)

1. **Entrées revérifiées par sha256** : couche `245c91b0…` (cache de I) ; `InRelease` de `noble` (`cdb2f31d…`) et de `noble-security` (`b5e9600a…`), égaux aux journaux du relevé ; `Packages` et `Packages.xz` de `main` et `universe`, contre l'`InRelease`.
2. **Racine extraite** de la couche dans `~/.cache/supply-chain-poc/16/u24-l1/racine`, sous `unshare --map-auto --map-root-user` (propriétaires gardés). Le miroir local est **copié** sous `umask 022`, en 0644 (le cache est en 0600, et apt lit en `_apt` : leçon de `d12-l1.sh`), puis monté en lecture seule sous `/miroir` : `dists/noble` et `dists/noble-security`, avec `main` et `universe`, `Packages`, `Packages.xz` et leurs copies `by-hash/SHA256/<sha256>`.
3. **Simulation**, dans `unshare -n -m -p --fork` puis `chroot` :
   - les sources de l'image sont écartées (`Dir::Etc::SourceList` vers un fichier qui ne nomme que le miroir, `Dir::Etc::SourceParts` vers un dossier vide) ;
   - les listes vont dans un dossier à part (`Dir::State::Lists`), si bien que la racine garde des listes vides, comme dans la tâche ;
   - signatures vérifiées par l'apt de l'image avec son trousseau (I6), **sans `trusted=yes`** ;
   - `apt-get update`, avec la configuration de l'image (`docker-gzip-indexes` compris) : un échec ici est un **échec du miroir**, pas de l'amorce. Il s'arrête avec sa cause, se corrige dans le script et se reprend en local, sous le même accord ;
   - puis `apt-get install -s --no-install-recommends mmdebstrap xz-utils`.
4. **Lecture** : toutes les lignes `Inst`, **mises à jour comprises**. Une mise à jour s'écrit `Inst nom [ancienne] (nouvelle …)`, forme que l'analyse de `d12-l1.sh` n'a jamais vue. Les lignes `Remv` sont comptées. Toute mise à jour est nommée et rapprochée des 12 plus anciens de I4 ; tout refus lié aux 26 plus récents est consigné.
5. **Arrêt** si `install -s` refuse (et lui seul) : la cause (lignes `E:` et lignes de dépendances d'apt) va au journal, puis une question de repli suit, comme promis dans la question de l'amorce.
6. **Écriture** : la liste de l'amorce, au format de [`paquets.txt`](../../06-deb-sbuild/builder/paquets.txt) (nom, version, architecture, sha256, taille, chemin), dans le cache et au journal.

### 2. `reseau` (forme A seulement : `snapshot.ubuntu.com`)

- **Plafond vérifié avant la première requête** : 40 fichiers et 40 000 000 octets au plus, d'après les tailles de l'index. Au-delà, arrêt sans aucune requête.
- Mêmes règles que N3 : `curl -q`, HTTPS seul, sans `-L` ; au plus une redirection par requête, vers le même hôte ; arrêt sur 5xx, `000` ou taille fausse ; aucune reprise sans nouvel accord.
- sha256 et taille de chaque `.deb` contre l'index vérifié. Hôtes vus relevés, comme en N3 (noms vus, pas connexions prouvées).
- Les `.deb` sont gardés sous `16/u24-l1/paquets` jusqu'à T. Comme pour N3, aucune trace n'en va à Grafana : c'est un téléchargement depuis l'hôte, hors du cluster et de Zot.

### 3. `local` (sans réseau)

1. **Installation réelle de l'amorce** dans la racine extraite, dans `unshare -n` puis `chroot` : `apt-get install -y --no-install-recommends <fichiers>`, la commande de `construire-builder`, avec les `.deb` copiés en 0644 et montés en lecture seule. **Sans `DEBIAN_FRONTEND`**, comme la tâche ; l'entrée standard est `/dev/null`, comme dans un pod ; `timeout 600`. Le code 124 se lit « attente de debconf » (`tzdata`), pas comme un échec de l'amorce : la variante de T devra alors porter `DEBIAN_FRONTEND=noninteractive`, et une reprise locale avec ce réglage suit sous le même accord.
2. **Témoin** : le `status` de dpkg après l'installation égale celui d'avant, plus la liste simulée (noms et versions, mises à jour comprises). Le `status` n'est pas écrit au journal : il porte des lignes `Maintainer`.
3. **Contrôles** : `xz --version`, `mmdebstrap --version`, et la présence de `/usr/share/mmdebstrap/hooks/file-mirror-automount`, que la tâche emploie. La liste du dossier `hooks/` et ce que la documentation intégrée au script (POD de `/usr/bin/mmdebstrap`) dit de `merged-usr` vont au journal : BE1 et T en auront besoin.
4. **Simulations**, avec les deux sources `deb [check-valid-until=no] file:///miroir noble main universe` et `… noble-security main universe`, dans cet ordre :
   - **racine** : `mmdebstrap --simulate --mode=root --variant=minbase --include=<les cinq ci-dessus> --debug noble <cible vide>` ;
   - **chroot** : la même commande, en `--variant=buildd` et sans `--include`.
5. **Écriture** des trois listes sous `ubuntu2404/` (`amorce-noble.txt`, `racine-noble.txt`, `chroot-noble.txt`), si A4, L1, L3, L4 et L6 tiennent.
6. **Nettoyage** : la racine extraite est effacée par `unshare --map-auto --map-root-user find <chemin littéral> -delete`. Les `.deb` restent.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| A1 | Les entrées ont les sha256 attendus : 1 couche, 2 `InRelease`, 8 index | sha256 recalculés |
| A2 | L'apt de l'image accepte les deux `InRelease` avec son trousseau | code 0 ; aucune ligne `NO_PUBKEY` ni `not signed` |
| A2b | `apt-get update` sur le miroir local se termine avec le code 0, malgré `docker-gzip-indexes` et sans `Packages.gz` | code ; lignes `Err` : 0 |
| A3 | Aucun accès réseau dans `amorce` et `local` : l'espace de noms n'a que `lo` | interfaces vues ; lignes `Get`, `Hit`, `Ign` ou `Err` en http(s) : 0 |
| A4 | **L'amorce est satisfiable** avec `noble` et `noble-security` | simulation : code 0, 0 ligne `Remv` |
| A5 | Aucune mise à jour parmi les 12 plus anciens, aucun des 26 plus récents touché (confiance moyenne) | lignes `Inst` avec `[ancienne]` : 0 |
| A6 | L'amorce contient `mmdebstrap` 1.4.3-6, `xz-utils` 5.6.1+really5.4.5-1ubuntu0.4, `perl`, `python3` et `tzdata` ; **seul mmdebstrap vient de `universe`** | présence ; chemins sous `pool/universe` |
| A7 | L'amorce compte entre 15 et 35 paquets (**extrapolation** depuis les 20 de bookworm, plus `xz-utils`) ; non bloquant | compte |
| R1 | Le plafond tient ; chaque requête rend 200 ; sha256 et tailles égaux à l'index ; seul `snapshot.ubuntu.com` est vu | journal de `reseau` |
| L1 | L'installation réelle de l'amorce se termine avec le code 0, sous espace de noms utilisateur, sans `DEBIAN_FRONTEND` et l'entrée sur `/dev/null` (confiance moyenne : debconf de `tzdata`) | code ; 124 lu à part |
| L2 | Le témoin tient : `status` d'après = `status` d'avant + liste simulée ; `xz` et mmdebstrap 1.4.3 présents, et le crochet `file-mirror-automount` aussi | différence : 0 ; versions ; présence |
| L3 | La simulation de la racine se termine avec le code 0 ; elle contient les cinq paquets de `--include` aux versions lues, et chaque paquet `Essential: yes` de l'index ; **seul mmdebstrap vient de `universe`** | code ; présence ; chemins |
| L4 | La simulation du chroot se termine avec le code 0 ; elle contient `build-essential`, `dpkg-dev` 1.22.6ubuntu6.6 et chaque paquet `Essential: yes` de l'index ; **aucun paquet de `universe`** | code ; présence ; chemins |
| L5 | **Critère de N3** : le chroot retient `libc6` 2.39-0ubuntu8.13, ainsi que `libstdc++6`, `libgcc-s1` et `libatomic1` 14.2.0-4ubuntu2~24.04.1 ; leurs sha256 d'index égalent ceux des `.deb` de N3 (`e6fe66bf…`, `a51f8de7…`, `aa7fadbe…`, `fe49cbbc…`) | versions ; sha256 |
| L6 | Chaque paquet des trois listes est dans l'index de `noble` ou de `noble-security`, à la version simulée | rapprochement : 0 manquant |
| L7 | Le chroot compte entre 110 et 160 paquets (**extrapolation** depuis 122 pour trixie et 141 pour bookworm) ; la racine est comptée sans borne, faute de précédent comparable lu ; non bloquant | compte |
| L8 | Rien n'est écrit hors de `16/u24-l1`, des journaux et des trois listes ; la racine extraite est effacée à la fin | `find` avant et après |

**Si L5 échoue**, P6 et P7 de N3 ne valent plus : arrêt avant T, et question. **Si `universe` apporte d'autres paquets que mmdebstrap** (A6, L3, L4), ils exigent un verdict au doc 04 avant T, puisque le verdict de noble exclut `universe` : arrêt avant T, et question.

Sous la forme B, A1 à A7 restent identiques. R1, L1 et L2 disparaissent. L3 à L7 sont mesurées avec la graine et restent provisoires.

## Commandes et effets

- **Commandes** : `python3 -I`, `sha256sum`, `tar`, `unshare`, `chroot`, l'`apt-get` de l'image, le mmdebstrap de l'amorce installée, `curl -q` (étape `reseau` seulement), `find -delete`. Aucun `kubectl`, aucun ssh, aucune écriture ni lecture dans Zot, aucune signature, pas de sudo.
- **Hôte externe** (forme A) : `snapshot.ubuntu.com`, et lui seul.
- **Effets laissés** : `16/u24-l1/paquets` (les `.deb` de l'amorce, données de tiers, hors git), les journaux `resultats/u24-l1-amorce.log`, `-reseau.log` et `-local.log` (chemins personnels remplacés par `~`), et les trois listes sous `ubuntu2404/`.

## Limites

- **Aucun chroot noble réel ne sert de témoin**, contrairement à trixie en L1 de bookworm. Les contrôles qui font foi restent BE1, puis B (liste égale au `dpkg/status` du chroot bâti).
- L'installation de l'amorce se fait sous espace de noms utilisateur, et non en root dans une VM Kata. Un écart de `postinst` y reste possible ; le pod d'essai de T le verra.
- La simulation n'exécute aucun crochet. Les crochets de la tâche (`useradd`, `subuid`, `hostname`) n'installent aucun paquet.
- `xz` dans la VM de rejeu reste à voir en RV.

## Accord et script

Question posée à 2026-12-11T16:25:25Z ; réponse « **Autoriser A (Reco.)** », verbatim, à 17:09:41Z (journal de la session). Elle vaut le lancement des trois étapes de la forme A (`amorce`, `reseau`, `local`), `snapshot.ubuntu.com` seul, sous le plafond, reprises locales incluses et aucune reprise réseau.

Script : [`u24-l1.sh`](../u24-l1.sh), écrit après la réponse, commité, puis relu par le conseiller avant tout lancement. Une étape n'est admise que si la précédente a écrit sa ligne de bilan (`bilan : téléchargement admis`, puis `bilan : paquets complets`).

Relu par le conseiller sur `dc60ea51`. Retouches faites ensuite, **non relues** :
- le dossier des listes d'apt est créé avant le `chroot` ;
- **une racine neuve par étape**, extraite de la couche et effacée à toute sortie : une reprise locale part d'un état propre, journal renommé en `-passageN.log`. Le `status` d'avant est pris dans `local` ;
- le montage lié en lecture seule dans l'espace de noms, sans précédent dans `d12-l1.sh` (qui copiait le miroir), a été **essayé seul** sur un dossier vide du même système de fichiers (`/home`, ext4) : code 0, écriture refusée ; dossier d'essai effacé ;
- A5 exige 12 et 26 classes relues dans le journal de I, pour ne pas passer à vide ;
- **contrôle ajouté à L3 et L4** : chaque paquet `Essential: yes` de l'index figure dans la liste, pour qu'une liste tronquée ne passe pas L6 (le témoin de `--simulate` valait pour mmdebstrap 1.5.7, pas pour 1.4.3) ;
- les listes sont écrites même si `universe` est en écart : l'écart bloque T et va à la question.

## Passage 1 d'`amorce` (2026-12-11T17:18:34Z à 17:18:35Z, code 1) : échec du miroir

Journal : [`u24-l1-amorce-passage1.log`](u24-l1-amorce-passage1.log), 19 cas, 3 écarts.

- A1 tenue (couche, deux `InRelease`, huit index). A2 tenue : aucune ligne `NO_PUBKEY` ni « not signed ». A3 tenue : `lo` seule, aucune ligne en http(s).
- **Écart A2b** : `apt-get update` rend 100, avec quatre lignes `Err`. Le fichier `docker-gzip-indexes` de l'image (`Acquire::GzipIndexes`, ordre `gz`) ne fait demander que `Packages.gz`. Ce fichier est listé dans l'`InRelease` mais absent du cache. Comme prévu, c'est un **échec du miroir, pas de l'amorce** : l'arrêt est intervenu avant `install -s`.
- Avertissement d'apt, sans effet sur le résultat : `_apt` ne peut pas écrire dans le dossier des listes, et le téléchargement local se fait donc en root dans l'espace de noms.
- **Correction** (reprise locale, couverte par l'accord) : `docker-gzip-indexes` est retiré de la racine extraite d'`amorce` seulement. Il ne règle que le format des index, pas la résolution. La racine de `local` le garde, puisque `local` ne lance pas `apt-get update`. La prédiction A2b n'est pas corrigée : elle reste en écart.
- Racine de l'étape effacée (L8), rien d'autre écrit.

**Correction de la correction** (après le conseiller, sur `4e496817`) : « `local` ne lance pas `apt-get update` » est faux. `mmdebstrap --simulate` lance son propre `apt-get update` sur le miroir, dans une racine qui garde `docker-gzip-indexes`. Le geste ne change pas : la tâche réelle lancera mmdebstrap dans cette image, avec ce fichier. **Prédiction écrite avant `local`** : l'apt de mmdebstrap ne lit pas la configuration de l'hôte (il redirige `Dir` vers la cible), donc L3 et L4 passent sans `Packages.gz` (confiance moyenne). Si L3 échoue sur `Packages.gz`, c'est un constat pour T et non un échec de liste : `local` sera repris en local, sans ce fichier, et la contrainte consignée. **Pour T, dans tous les cas** : la variante noble de `prefetch-deb` tourne aussi dans cette image, avec ce réglage ; à lire avant ses prédictions. Le délai de l'installation passe de 600 à 180 s.

**Attendu du passage 2** (écrit avant son lancement) : A2b tenue cette fois (code 0, 0 ligne `Err`) ; l'avertissement sur `_apt` revient, sans effet ; le reste comme prédit. L'écart d'A2b au passage 1 reste un écart.

## Résultat

**Passage 2 d'`amorce`** (2026-12-11T17:21:40Z à 17:21:45Z, [journal](u24-l1-amorce.log), 37 cas, 0 écart), conforme à l'attendu : A2b tenue cette fois ; A2 à A7 tenues. 21 paquets, 15 935 328 octets ; **aucune mise à jour** (ni des 12 plus anciens, ni des 26 plus récents) ; `tzdata` 2026f-0ubuntu0.24.04.1 entre bien dans l'amorce.

**`reseau`** (17:21:56Z à 17:22:09Z, [journal](u24-l1-reseau.log), 0 écart) : 21 requêtes en 200, tailles et sha256 égaux à l'index, seul `snapshot.ubuntu.com` vu ; R1 tenue. Les `.deb` restent dans `16/u24-l1/paquets` jusqu'à T.

**`local`** (17:22:19Z à 17:22:34Z, [journal](u24-l1-local.log), 41 cas, 0 écart) :
- **L1** : l'installation réelle rend 0 en moins de 180 s, sans `DEBIAN_FRONTEND`. debconf retombe de Dialog sur Readline, puis sur Teletype, sans attente ; le journal ne nomme pas le paquet en cause. Le comportement sous Kata reste à voir au pod d'essai de T. Le même avertissement sur `_apt` revient, sans effet.
- **L2** : témoin tenu (92 paquets avant, 113 après, différence 0) ; `xz` 5.4.5 ; mmdebstrap 1.4.3 ; crochet `file-mirror-automount` présent. Crochets livrés : `busybox`, `copy-host-apt-sources-and-preferences`, `eatmydata`, `file-mirror-automount`, `jessie-or-older`, `maybe-jessie-or-older`, `maybe-merged-usr`, `merged-usr`, `no-merged-usr`.
- **`docker-gzip-indexes` gardé dans la racine de `local`** : mmdebstrap a simulé la racine et le chroot sans `Packages.gz`. La prédiction tient : son apt ne bute pas sur ce réglage. C'est un constat pour T, où `prefetch-deb` tournera aussi dans cette image : à relire avant ses prédictions.
- **L3** : racine, 212 lignes `Inst`, **171 paquets**, 56 059 892 octets ; les cinq paquets de `--include` aux versions lues ; les 23 paquets `Essential: yes` présents ; `universe` : mmdebstrap seul.
- **L4** : chroot, **132 paquets**, 104 517 806 octets ; `build-essential` ; `dpkg-dev` 1.22.6ubuntu6.6 ; les 23 `Essential: yes` ; aucun paquet de `universe`.
- **L5, critère de N3, tenu** : `libc6` 2.39-0ubuntu8.13, `libstdc++6`, `libgcc-s1` et `libatomic1` 14.2.0-4ubuntu2~24.04.1, sha256 d'index égaux à ceux des `.deb` de N3. P6 et P7 de N3 restent valides.
- **L6, L7 et L8** tenues : 0 paquet hors index ; chroot entre 110 et 160 ; racine de chaque étape effacée, rien d'autre écrit.

**Listes écrites** sous [`ubuntu2404/`](../ubuntu2404/) :
- `amorce-noble.txt` : 21 lignes, `6d464f5b…` ;
- `racine-noble.txt` : 171 lignes, `bec5b2ad…` ;
- `chroot-noble.txt` : 132 lignes, `81868f6e…`.

Les 21 paquets de l'amorce sont aussi dans la racine.

**Contrôle ad hoc** (commandes locales à 17:25:16Z, non archivées en journal, sur le précédent de `d12-l1`) : aucun nom en double dans les trois listes. Les lignes `Inst` en trop (212 pour 171 dans la racine, 157 pour 132 dans le chroot) sont des **doublons exacts** : 171 et 132 lignes distinctes, autant de noms distincts. L6, qui compare des triplets, ne masque donc pas un même nom à deux versions.

**`/usr` fusionné, lu dans la documentation intégrée de 1.4.3** : mmdebstrap fait un chroot fusionné ou non **selon que les paquets qui le mettent en place sont installés**. Or `usrmerge` et `usr-is-merged` sont absents des index de noble. L'état réel de `/usr` dans le chroot noble n'est donc **pas déterminé ici** : BE1 et B le montreront.

**Écarts du jalon** :
- A2b au passage 1, journal gardé en `-passage1.log` ;
- la forme : téléchargement de l'amorce, contraire à « aucun nouveau téléchargement maintenant » (question de l'amorce), posé comme question ;
- la phrase « `local` ne lance pas `apt-get update` », fausse et corrigée avant `local`.

**Limite inchangée** : aucun chroot noble réel n'a servi de témoin. BE1, puis B, font foi.

## Relectures

- Le conseiller a relu l'orientation avant l'écriture, puis le texte après `4c253980`. Retouches faites ensuite, **non relues** : `tzdata` et debconf (L1, entrée `/dev/null`, code 124), échec du miroir séparé (A2b, copies en 0644, `by-hash`), tailles des index, documentation intégrée de mmdebstrap.

## Budget

L'estimation de la 16 (4 pw, 160 h) est dépassée par le calendrier depuis 14:00:45Z le 11/12 : la borne calendaire valait 162,3 h à 16:20:44Z, depuis 2026-12-04T22:00:45Z. Le seuil des 2× (320 h) n'est pas atteint.
