# Brique 16, Ubuntu 24.04, jalon T : variantes noble de `prefetch-deb`, `preparer-builder` et `construire-builder` (prédictions)

Écrit le 14/12/2026, à partir de 16:08:19Z (`date -u`), après le « continue » du propriétaire de 16:01:52Z (journal de la session). Ce mot ne vaut que la préparation à sec.

**Lectures locales seulement** : le dépôt, les journaux archivés et les caches `16/u24-i` (couche `245c91b0…` lue en flux par `tarfile`) et `16/u24-be1`. Aucune requête externe, aucun `kubectl`, ni Zot, ni VM, ni signature.

Le conseiller a relu l'orientation avant l'écriture. Ses points sont repris ci-dessous :
- sonde HTTP d'abord ;
- témoin `835c2f4a…` à recette égale ;
- racine jamais bâtie ;
- trois tâches et non deux ;
- outils de l'image à lire ;
- recomptage des listes en python.

**Rien n'est lancé.** Les copies et le script s'écrivent après l'accord. Ils sont ensuite commités, relus, puis lancés.

Modèle : [T de bookworm](d12-t-predictions.md). Sources : [dessin noble](u24-dessin.md), [L1](u24-l1-predictions.md), [BE1](u24-be1-predictions.md), [voies et BE1b](u24-voies-question.md), [sbuild 0.85.7](u24-sbuild085-question.md), [forme de Node](u24-node-forme-question.md), [N4](u24-node-n4-predictions.md).

## Ce que fait T

**Ce T est plus gros que celui de bookworm** : trois tâches au lieu de deux, une image neuve pour deux d'entre elles, une racine jamais bâtie, et Node en plus de Go.

| Objet | Source (signée, la plus proche) | Copie (non signée, écrite après l'accord) |
|---|---|---|
| `prefetch-deb` | `debian12/taches/prefetch-deb.signee.yaml`, bundle `16-d12` `c97c73d4…` | `ubuntu2404/taches/prefetch-deb.yaml` |
| `preparer-builder` | `07d-deb-go126/builder/preparer-builder.signee.yaml`, bundle `b4635986…` | `ubuntu2404/taches/preparer-builder.yaml` |
| `construire-builder` | `debian12/taches/construire-builder.signee.yaml`, bundle `16-d12` `fda4f065…` | `ubuntu2404/taches/construire-builder.yaml` |
| pipeline `builder-sbuild` | `debian12/pipelines/builder-sbuild.signee.yaml`, bundle `16-d12` `433eeb03…` | `ubuntu2404/pipelines/builder-sbuild.yaml` (envoi 2) |

- Les noms des tâches et de la pipeline sont gardés, comme pour bookworm : la porte reste hors de cette brique. Les bundles prennent l'étiquette **`16-u24`** ; `16` et `16-d12` ne sont jamais déplacées.
- **Image** de `prefetch-deb` et de `construire-builder` : l'amorce `sc-stockage.poc.test:5000/amont/library/ubuntu@sha256:b7521181…`, digest relu dans le journal de I au moment d'écrire les copies. La graine ne revient par aucune tâche (« Garder ubuntu:24.04 (A) »).
- **Image** de `preparer-builder` : inchangée, `plateforme/outils-horodatage@sha256:c7bebae2…`.
- **Constructeur publié** (envoi 2) : `builds/builders/sbuild-ubuntu2404`, nom proposé au dessin et confirmé ici. Chroot sous `opt/sbuild/noble-amd64.tar`.

## Lectures faites pour ces prédictions (14/12)

- **Couche de l'image** (`245c91b0…`, lue en flux) :
  - présents : `usr/lib/apt/apt-helper` (fichier), `usr/lib/apt/methods/http` (fichier), `methods/https` (lien vers `http`), `methods/file`, `sha256sum`, `stat`, `find`, `cp`, `mkdir`, `id`, `cut`, `tail`, `wc`, `date`, `apt-get` ; `sh` est un lien vers `dash` ; `awk` passe par `/etc/alternatives/awk`, lien vers `/usr/bin/mawk`, présent ;
  - **absents** : `etc/ssl/certs/ca-certificates.crt` et `usr/share/ca-certificates`, et le paquet `ca-certificates` n'est pas dans `var/lib/dpkg/status` ; `xz` et `unxz` ;
  - `etc/apt/apt.conf.d/docker-gzip-indexes` est présent (constat de L1).
- **Politique de sortie en service**, lue le 07/12 ([`d12-t-banc.log`](d12-t-banc.log), ligne 8) : sélecteur `tekton.dev/task: prefetch-deb`, DNS, puis `0.0.0.0/0` hors adresses privées, **en 80/TCP seul**. Elle n'a pas été relue depuis.
- **Forme du miroir mesurée par BE1** (cache `16/u24-be1/miroir`) : pour chacune des deux poches et chacun des deux composants, `Packages`, `Packages.xz` et leurs deux copies by-hash. Il n'y a **pas de `Translation-en`**. Le journal de mmdebstrap n'a aucune ligne `Get` : on ne sait pas lequel des deux index apt a lu.
- **Origine du `Packages` non compressé** (lue après la première relecture) : il n'a **jamais été téléchargé**. Le relevé l'a produit sur l'hôte par `xz -dc` ([`u24-releve.sh`](../u24-releve.sh), ligne 132). La tâche ne peut pas le refaire : l'image n'a pas `xz`. La variante prend donc **`Packages.xz` seul**, avec ses copies by-hash, comme `prefetch-deb` de bookworm, mais sans `Translation-en`. Comme cette forme n'a jamais servi à bâtir le chroot noble, elle est **éprouvée hors ligne dans `sec`** (T-0) avant tout banc.
- **Fragilité du service** : au relevé, `snapshot.ubuntu.com` a répondu 502 et 500 aux `Packages.xz` de `noble-security` ([`u24-releve-reseau.log`](u24-releve-reseau.log), lignes 35 à 38), et il a fallu une reprise. Le banc n'a pas de reprise : un 5xx arrêterait `prefetch`.
- **Taille des index** (InRelease du relevé, journal de BE1, lignes 5 à 20) : les 4 `Packages.xz` font 19 037 416 octets, 38 074 832 avec les copies by-hash. Les `InRelease` font 255 850 et 126 127 octets.
- **`passwd` absent du chroot noble** (il est dans celui de bookworm) : sans effet à la lecture. En mode `unshare`, sbuild 0.85.7 crée le groupe et les utilisateurs de build **depuis l'extérieur du chroot**, par `/usr/sbin/useradd --root` et `groupadd --root` de la racine (`ChrootUnshare.pm`, lignes 390 à 406 : « create users from outside the chroot »). Dans le chroot, il n'appelle que `getent` (`ChrootSetup.pm`, lignes 52 et 69), qui vient de `libc-bin`, présent dans la liste. `passwd` est dans la racine. La mesure reste au banc de D.
- **Listes**, recomptées en python (le `comm` du premier essai était faussé par la locale) :
  - l'amorce (21) est incluse dans la racine (171) ; le chroot (132) a 34 chemins hors de la racine ; **l'union fait 205 chemins, 121 106 378 octets** ;
  - `universe` : `mmdebstrap` seul, dans l'amorce et la racine ; aucun dans le chroot ;
  - `xz-utils` est dans l'amorce, la racine et le chroot ; `libatomic1` est dans le chroot ; `passwd` (pour le crochet `useradd`) est dans la racine, pas dans le chroot ; `ca-certificates` n'est dans aucune des trois.
- **`preparer-builder`** est figée sur Go : nom `go*.linux-amd64.tar.gz` (ligne 71 de la source non signée) et dossier `go/` (ligne 67). Node demande donc une variante.
- **Node** : artefact `entrees/builders/node@sha256:dcfc491f…` (N4, définitif). Fichier `node-v26.15.0-linux-x64.tar.xz`, 34 798 980 octets, sha256 `8cca2e7a…`. Témoin `bin/node` : 152 966 624 octets, sha256 `8d6c23ef…`.
- **Go** : `entrees/builders/go@sha256:2dfbca42…`, `go1.26.11.linux-amd64.tar.gz`, 66 999 944 octets, sha256 `9849f4e0…` (banc de bookworm).
- **Recette de BE1b** ([`u24-be1b.sh`](../u24-be1b.sh), lignes 107 à 118) : `--mode=root --variant=buildd --format=tar --skip=output/dev` ; crochet `file-mirror-automount` ; quatre crochets (`hostname`, `resolv.conf`, `sources.list` final en **`https://snapshot.ubuntu.com/ubuntu/20261210T000000Z`**, `rmdir -p` du point de montage) ; deux sources `noble` et `noble-security`, `main universe` ; `SOURCE_DATE_EPOCH=1796860800`.

## Dessin

### Un seul arbre, un seul prefetch

La racine et le chroot sont tous deux en `noble` + `noble-security`, `main` et `universe`. Contrairement à bookworm (racine trixie, chroot bookworm), **un seul arbre suffit** :

- une seule tâche `prefetch` dans la pipeline, sur l'**union de 205 chemins**, écrite sous `miroir/` ;
- `dists/noble/` et `dists/noble-security/`, chacun avec `InRelease`, puis `Packages.xz` de `main` et `universe` et leurs copies by-hash. Pas de `Packages` non compressé (voir les lectures), pas de `Translation-en` ;
- chemins admis : `pool/main/*.deb` et `pool/universe/*.deb`, rien d'autre ;
- `construire-builder` perd son workspace `chroot` et sa seconde revérification : la racine et le chroot lisent le même `entrees`.

**Écarté** : deux prefetch, comme pour bookworm. Ils téléchargeraient deux fois les index (19 Mo) et les 98 paquets communs, pour deux arbres identiques par construction.

### HTTP pour le téléchargement, HTTPS dans `sources.list`

- `prefetch-deb` télécharge depuis **`http://snapshot.ubuntu.com/ubuntu/20261210T000000Z`**. HTTPS est impossible sans autre décision : l'image n'a pas de certificats, et la politique en service n'ouvre que le port 80.
- **L'intégrité ne dépend pas du transport**, comme pour bookworm :
  - le sha256 de chaque `InRelease` est fixé par la pipeline (`cdb2f31d…` pour `noble`, `b5e9600a…` pour `noble-security`, journal de BE1, lignes 4 et 13) ;
  - le sha256 de chaque index est lu dans l'`InRelease` ;
  - le sha256 de chaque `.deb` vient de la liste ;
  - `apt-helper download-file` vérifie le hash, et la tâche le revérifie.
- **Le service de `snapshot.ubuntu.com` en HTTP n'est pas mesuré.** Toutes les mesures de la 16 sont passées en HTTPS. D'où la sonde H, en premier envoi.
- Le `sources.list` final de la racine et du chroot garde **l'URL HTTPS de BE1b**. C'est la condition du témoin `835c2f4a…`. sbuild tourne avec `--no-apt-update`, donc ce fichier n'est pas lu pendant les builds.
- `construire-builder` prend donc ce paramètre `instantane` en `https://`. Il ne sert qu'à écrire `sources.list`. Le script du rejeu devra écrire la même chaîne.

### Le levier sur le chroot seul

- **`mm chroot buildd --skip=output/dev`** : l'option passe par `"$@"` de la fonction `mm`, qui est inchangée.
- **`mm racine` n'a pas le levier.** La racine est la couche de l'image, et sa forme ne fait l'objet d'aucune comparaison de rejeu.
- **Critère nommé « `./dev` vide »**, ajouté à la tâche : après `mm chroot`, aucune entrée sous `./dev/` dans `chroot.tar`, sinon arrêt fermé. Pour la première fois, le chemin **avec `mknod`** est joué : le pod est privilégié et `--mode=root` y est le vrai root. Le nettoyage dépend alors de `run_cleanup` et de son test `-e`, lu et non mesuré.

### Témoin gratuit : le chroot sans Go ni Node

La tâche imprime déjà « chroot sans Go amont : sha256 … ». **Prédiction : `835c2f4a…`, 386 048 000 octets**, soit le tar de BE1b.

Ce qui est égal à BE1b :
- mmdebstrap 1.4.3, venu des mêmes `.deb` de l'amorce ;
- les `.deb` du chroot ;
- la SDE ;
- les crochets à l'octet, `sources.list` en `https` compris ;
- `--variant=buildd`.

Ce qui diffère :
- le chemin du miroir (`/workspace/entrees` contre `/miroir`) ;
- le vrai root contre un root d'espace de noms ;
- `mknod` disponible ;
- le noyau de l'invité Kata ;
- l'ordre de `--skip=output/dev` par rapport à `--hook-dir`.

Le relevé par entrée de l'archive intérieure est fait **à chaque fois** dans le pod, par un second `exec`. Il comprend nom, type, mode, propriétaire, taille, date, cible de lien et sha256 du contenu. Il est comparé au même relevé du `a1` de BE1b (`16/u24-be1b/`, cache gardé jusqu'à BE2). Ainsi, une somme différente s'explique sans repasser.

### Node au chroot

- **Emplacement proposé : `/usr/local/bin/node`**, mode 0755. La question de la forme donnait `./usr/local/node/bin/node` « par exemple » ; `/usr/local/bin` est déjà dans le chemin par défaut. Le chemin que fixe sbuild 0.85.7 n'est **pas lu** : D le fixera dans `debian/rules` s'il le faut. Le propriétaire peut refuser cet emplacement.
- Après Go, la tâche extrait `node-v26.15.0-linux-x64/bin/node` de l'archive revérifiée (`tar -xJf`, avec le `xz` de l'amorce). Elle exige le sha256 `8d6c23ef…`, puis ajoute `./usr/local/bin/node` à `chroot.tar` avec les options de l'ajout de Go (`--owner=0 --group=0 --numeric-owner --mtime=@0`).
- Le binaire n'est **pas exécuté** dans le pod : la racine de l'image n'a pas `libatomic1`, que N3 a exigée.
- Le script du rejeu fera le même ajout, dans le même ordre (Go, puis Node).

### `preparer-builder` : une variante Go et Node

Même nom. Elle reçoit les paramètres `go-archive`, `go-sha256`, `node-archive` et `node-sha256`. Elle produit deux résultats, `GO_ARCHIVE_ARTIFACT_INPUTS` et `NODE_ARCHIVE_ARTIFACT_INPUTS`, que Chains inscrit dans la provenance. Elle écrit `go/` et `node/`, avec la même garde `entrees/*@sha256:*` et le motif `node-v*-linux-x64.tar.xz`. L'image est inchangée. `construire-builder` gagne un workspace `node`, en lecture seule.

### Racine noble : première construction réelle

`mm racine minbase --include=sbuild=0.85.7,libsbuild-perl=0.85.7,mmdebstrap=1.4.3-6,uidmap=1:4.13+dfsg1-4ubuntu3,iproute2=6.1.0-1ubuntu6` ([L1](u24-l1-predictions.md), ligne 30), avec les trois crochets `useradd`, `subuid` et `subgid` de la tâche. L1 l'a **simulée** (171 paquets). Ni BE1 ni BE1b ne l'ont bâtie.

### Volume

| Contenu | Octets | Nature |
|---|---|---|
| `.deb` de l'union | 121 106 378 | calcul sur les listes |
| `Packages.xz` avec by-hash | 38 074 832 | calcul sur l'InRelease |
| archives Go et Node | 101 798 924 | lu |
| `image.tar` | de l'ordre de 1,1 à 1,3 Go | **extrapolation** : racine noble inconnue, chroot de 386 Mo plus Go et Node |

Le total est de l'ordre de 1,4 à 1,6 Go : **la marge sous les 2 Gi du gabarit des pipelines est mince** (extrapolation). Le PVC du banc est donc porté à **3 Gi**. La taille du workspace de la PipelineRun se règlera aux prédictions de B. La place de `sc-build` n'est pas relue depuis le 04/12 (environ 13,8 Go libres alors).

## Étapes prévues (script `u24-t.sh`, écrit après l'accord)

| Étape | Lieu | Accord |
|---|---|---|
| `sonde` | hôte : deux GET en HTTP vers `snapshot.ubuntu.com` | **envoi 0, accord nommé** |
| `sec` | hôte seul : bâti hors ligne de la forme de l'arbre (T-0), rendu des trois copies, contrôles, segment joué hors réseau, Zot jetable | aucun (préparation) |
| `banc` | cluster, `builds` : PVC et pods nus, script entier de chaque copie ; tout retiré à la fin | **envoi 1** |
| `signer`, `bundles`, pipeline | hôte et vrai Zot, étiquette `16-u24` | **envoi 2** (prédictions écrites avant la question) |

## Prédictions

### `sonde` (envoi 0, hôte)

Deux requêtes, `curl -q -sS --proto '=http'`, **sans `-L`**, entrée `/dev/null`, `-w '%{http_code} %{redirect_url}'`, délai de 120 s, corps dans un sous-dossier neuf de `16/u24-t/`. Elles partent d'un **script commité et relu avant le lancement** (pas de bloc tapé, contrairement au téléchargement de sbuild), qui s'arrête au premier code autre que 200. **Reprises non comprises.**
- `http://snapshot.ubuntu.com/ubuntu/20261210T000000Z/dists/noble/InRelease` (255 850 octets attendus) ;
- le plus petit `.deb` de l'union dont le chemin n'a ni `+`, ni `~`, ni `%`, pour éprouver le chemin `pool/` sans question d'encodage : `pool/main/g/gcc-defaults/gcc-x86-64-linux-gnu_13.2.0-7ubuntu1_amd64.deb` (1 212 octets). 49 chemins de l'union contiennent l'un de ces caractères ; les chemins avec `+` sont passés par `apt-helper` pour bookworm (`base-files_13.8+deb13u7`), mais pas encore vers `snapshot.ubuntu.com`.

| N° | Prédiction | Confiance |
|---|---|---|
| H1 | `InRelease` : code 200, sans redirection, sha256 `cdb2f31d…` | basse à moyenne (rien de lu) |
| H2 | `.deb` : code 200, sans redirection, sha256 et taille de la liste | basse à moyenne |

**Lecture écrite d'avance** :
- **H1 et H2 tenues** : HTTP est servi depuis l'hôte. Cela ne prouve pas le chemin du pod, qui reste T-9.
- **Redirection vers `https://`** (301, 302, 307 ou 308) : HTTP n'est pas servi. `prefetch-deb` sous A est **à redessiner avant toute copie**. Il faut soit ouvrir le port 443 et des certificats dans l'image (politique du cluster), soit une autre image pour cette tâche. C'est une décision du propriétaire, posée en question.
- **Code 200 avec une somme différente**, 5xx, 000 ou délai dépassé, ou tout autre code : arrêt et question, sans nouvelle requête. Un 5xx ou un 000 ne dit rien du service HTTP : il appelle une reprise, qui se demande.

### `sec` (hôte seul)

| N° | Prédiction |
|---|---|
| T-0 | **Forme `Packages.xz` seul, éprouvée hors ligne** : un arbre neuf sous `16/u24-t/`, avec la forme exacte qu'écrira la tâche (deux `InRelease`, quatre `Packages.xz` et leurs copies by-hash, les 132 `.deb` du chroot pris dans le cache de BE1), sert à un bâti 1.4.3 de la forme de BE1b (même méthode : `unshare` sans réseau ni sudo, `--mode=root`, sans `mknod`, `--skip=output/dev`). Attendu : rc 0 et **`835c2f4a…`**. La ligne `docker-gzip-indexes` de l'image est gardée. **Autre issue, écrite d'avance** : un échec d'apt sur les index, ou une autre somme, arrête T avant le banc. La forme de l'arbre est alors à revoir, avec une question si elle exige un téléchargement de plus |
| T-1 | **Sources ancrées hors d'elles-mêmes** : les trois fichiers signés, repoussés dans un Zot jetable sous `TZ=Europe/Paris`, donnent `c97c73d4…` et `fda4f065…` ([`d12-t2-bundles-pipeline.log`](d12-t2-bundles-pipeline.log), lignes 49 et 51) et `b4635986…` ([`builder-go-bundles.log`](../../07d-deb-go126/resultats/builder-go-bundles.log), ligne 6). Les signatures sont acceptées par la clé publique. |
| T-2 | **Diff normalisé** (JSON, annotation de signature exceptée). `prefetch-deb` : seuls l'image et le script changent, puisque les noms des paramètres et des résultats sont les mêmes. `preparer-builder` : `params`, `results`, `env` et le script ; l'image est égale. `construire-builder` : `params`, `env`, `workspaces` (`chroot` en moins, `node` en plus), l'image et le script. Dans les scripts, toute ligne hors des blocs énumérés au dessin est identique à la source : la fonction `mm`, l'installation de l'amorce, le contrôle de Go, l'ajout de Go et le layout OCI. Les comptes de lignes sont relevés, sans être jugés. |
| T-3 | **Segment joué hors réseau** : de la définition de `mm` jusqu'à `mm chroot` compris, avec un faux `mmdebstrap` qui imprime ses arguments. Le jeu se fait dans `unshare -n -m`, dans une racine extraite de la couche `245c91b0` du cache ; le script entier n'est jamais joué sur l'hôte. Attendu pour `chroot` : **les arguments de BE1b**, au chemin du miroir près et à la place de `--skip=output/dev` près. Pour `racine` : `--variant=minbase`, l'`--include` de L1 et les sept crochets. |
| T-4 | **Paramètres** lus dans les fichiers, jamais recopiés à la main : union de 205 chemins, 121 106 378 octets, tous sous `pool/main/` ou `pool/universe/` ; les 21 chemins de l'amorce y sont tous ; sha256 des `InRelease`, de Go, de Node et de `bin/node` égaux à leurs journaux. |
| T-5 | Le Zot jetable est effacé. Rien n'est écrit hors de `16/u24-t/`, du journal et des copies. |
| T-6 | Les copies ne contiennent ni `trixie`, ni `bookworm`, ni `snapshot.debian.org`, ni nom de VM, ni adresse IP nouvelle. Les adresses des témoins TCP de la source sont gardées telles quelles, comme pour bookworm. Le témoin DNS vise `snapshot.ubuntu.com`. |

### `banc` (cluster, envoi 1)

Pods nus, de la forme de T bookworm :
- `essai-u24-prefetch` : runc, image Ubuntu, UID 65532 ;
- `essai-u24-preparer` : runc, `outils-horodatage` ;
- `essai-u24-construire` : Kata, privilégié, 2 vCPU, 6 Gi, tmpfs de 4 Gi.

PVC `essai-u24-t` de 3 Gi.

| N° | Prédiction | Confiance |
|---|---|---|
| T-7 | Les trois formes passent le `--dry-run=server`. Les pods sont placés sur la zone `build`. L'image `amont/library/ubuntu` est tirée par les nœuds, ce qui est **neuf** ; le précédent est `amont/library/debian` dans la 06 | moyenne |
| T-8 | `prefetch` : deux `InRelease` aux sha256 fixés, 4 `Packages.xz` et leurs 4 copies by-hash, **205 paquets, 121 106 378 octets**, code 0. Sortie en HTTP vers `snapshot.ubuntu.com` par la politique en service, relue sans modification | moyenne (H ne vaut que depuis l'hôte ; 5xx vus au relevé, pas de reprise) |
| T-9 | `preparer` : archives Go (`9849f4e0…`) et Node (`8cca2e7a…`) tirées par digest, deux résultats écrits, code 0 | moyenne-haute |
| T-10 | `construire` : quatre témoins réseau en échec ; trois workspaces refusent l'écriture (`entrees`, `go`, `node`) ; l'arbre (2 `InRelease`, 4 `Packages.xz` et leurs copies by-hash, 205 paquets) et les deux archives sont revérifiés | haute |
| T-11 | Amorce installée hors ligne : 21 paquets, rc 0, puis `mmdebstrap 1.4.3`. Mesuré en L1 et BE1, hors cluster | moyenne-haute |
| T-12 | **Racine** : mmdebstrap rc 0 ; les paquets `install ok installed` sont **égaux aux 171 triplets** de `racine-noble.txt` (différence symétrique nulle, lue par un second `exec`) ; l'utilisateur `constructeur` existe. Couche racine non prédite | moyenne (première construction) |
| T-13 | **Chroot** : rc 0 ; une ligne « skipping output/dev as requested » ; **`./dev` vide** (critère nommé : dossier présent, 0 entrée dessous) | moyenne (chemin avec `mknod` lu, non joué) |
| T-14 | **Chroot sans Go ni Node : `835c2f4a…`, 386 048 000 octets** | moyenne |
| T-15 | Paquets du chroot égaux aux **132 triplets** ; `/usr` fusionné ; `sources.list` à deux lignes, en `https` ; **0 ligne `^ *W:`** (motif corrigé après T-13 de bookworm) | moyenne-haute |
| T-16 | Go ajouté (`go version go1.26.11`), puis `bin/node` ajouté à `./usr/local/bin/node`, sha256 `8d6c23ef…`. Couche du chroot, configuration et manifeste non prédits (première construction) | moyenne |
| T-17 | Pic du tmpfs sous 4 Gi, `memory.peak` relevé | moyenne |
| T-18 | Sorties des trois pods consultables dans Grafana (Loki, `espace="builds"`, `pod`), comptes seulement | moyenne |
| T-19 | Aucun TaskRun, aucune PipelineRun, aucune signature, aucune écriture dans Zot. Pods et PVC retirés à la fin, même en cas d'échec | haute |
| T-20 | Durée hors tirage des images : moins de 20 min. C'est la prédiction fragile : le débit de `snapshot.ubuntu.com` en HTTP n'est pas mesuré, et `prefetch` télécharge environ 140 Mo (paquets et index ; les copies by-hash sont faites sur place). Un dépassement sera un écart de durée, sans retouche après coup | basse |

### Lecture prévue des issues du banc (écrite avant le lancement)

| Issue | Lecture |
|---|---|
| T-8 à T-16 tenues | Recette, levier sur le chemin avec `mknod` côté 1.4.3, racine et ajouts tiennent : la signature (envoi 2) peut suivre |
| `./dev` non vide (T-13) | **Le levier est en cause** sur le chemin avec `mknod`. Repli nommé avant signature : « Comparer sans ./dev » (question des voies). Décision du propriétaire |
| `./dev` vide, somme ≠ `835c2f4a` (T-14) | Le relevé par entrée contre le `a1` de BE1b nomme les entrées. Une fuite du chemin du miroir met la copie en cause ; elle se corrige avant signature, par un nouveau passage. Une autre cause (noyau, root réel) se lit, puis se décide avec le propriétaire avant signature |
| écart sur T-12 (racine ≠ 171) | **La simulation de L1 est en cause** pour la racine : décision du propriétaire avant toute signature |
| échec de `prefetch` | Sortie réseau ou service : lecture de la politique en service, sans la modifier ; décision du propriétaire |
| arrêt avant `mm` | La copie est en cause (revérification, workspaces, amorce) : corrigeable, nouveau passage |

Ce banc rejoue le script entier de `construire-builder` : **il fait presque B**, sans Chains ni Zot. Son manifeste prédira celui de B si la construction est reproductible.

## Questions, dans l'ordre

1. **Maintenant, la sonde H** (envoi 0) :
   - « **Sonder HTTP (Reco.)** » : deux GET vers `snapshot.ubuntu.com` en HTTP, environ 257 Ko, depuis l'hôte, sans reprise. Le script est écrit après l'accord, commité et relu avant le lancement ;
   - « **Banc sans sonde** » : on écrit tout de suite les copies sur l'hypothèse HTTP. Si HTTP n'est pas servi, l'échec arrive au pod `prefetch`, et les copies et le script sont à refaire ;
   - « **Pas maintenant** ».
2. **Après H**, l'envoi 1 : « Banc complet » (T-7 à T-20), « Pods courts » (`id` et outils, sans téléchargement : un défaut de `construire-builder` ne se verrait qu'à B, après signature) ou « Pas maintenant ».

**Portée prévue pour l'envoi 1** :
- dans `builds` : le PVC `essai-u24-t` (3 Gi) et les trois pods nus, tous retirés à la fin, y compris par `delete --ignore-not-found` ;
- `--dry-run=server` des trois formes ;
- lecture en service (`kubectl get`) de la politique `prefetch-deb-sortie` avant le banc ;
- sortie du pod `prefetch` vers `snapshot.ubuntu.com` en HTTP (port 80), par la politique en service, sans la modifier ;
- tirages par les nœuds, depuis le vrai Zot et par digest : `amont/library/ubuntu@b7521181…` (neuf pour les nœuds), `outils-horodatage@c7bebae2…`, `entrees/builders/go@2dfbca42…` et `entrees/builders/node@dcfc491f…` (neuf) ;
- second `exec` dans le pod de construction pour les relevés (paquets, entrées) ;
- lecture de Loki par Grafana (comptes seulement).

Pas de Chains (aucun TaskRun), pas d'horodatage, pas d'affinity assistant (pods nus).

**Non couverts** : signature, écriture dans Zot, TaskRun, PipelineRun, changement de politique ou de configuration du cluster, action sur une VM (ssh compris), installation, `taches.yml`.

## Accords

- **Sonde H** : question posée le 2026-12-14 à 16:16:04Z, réponse à 16:18:58Z (journal de la session) : « **Sonder HTTP (Reco.)** », verbatim. Reprises non comprises. Script [`u24-t.sh`](../u24-t.sh), étape `sonde`, écrit après l'accord, commité, puis relu avant le lancement.
- **Choix de session** (même question, même heure) : « **Garder ces choix (Reco.)** », verbatim : `/usr/local/bin/node`, variante de `preparer-builder` pour Go et Node, prefetch unique de 205 chemins, `Packages.xz` seul éprouvé en T-0, PVC du banc à 3 Gi. Ce choix ne vaut que la préparation à sec : les copies s'écrivent après l'accord de l'envoi 1.

## Résultat de la sonde H (2026-12-14T16:22:11Z) : HTTP non servi

Journal : [`u24-t-sonde.log`](u24-t-sonde.log). Script relu sur `cd2f4976`, lancé sur `8ac88057`, dont les retouches (arrêt au premier écart, `-4`, `--noproxy '*'`, code de sortie de curl) ne sont pas relues.

- **H1 tombe** : `http://snapshot.ubuntu.com/ubuntu/20261210T000000Z/dists/noble/InRelease` répond **301**, redirection vers la même URL en `https://`, 0 octet reçu, code de sortie de curl 0. La redirection n'est pas suivie (pas de `-L`).
- **H2 n'est pas lancée** : arrêt au premier écart, comme prévu. Une seule requête est donc partie.
- **Lecture écrite d'avance appliquée** : HTTP n'est pas servi. `prefetch-deb` sous A est **à redessiner avant toute copie** ; c'est une décision du propriétaire, posée en question. Rien d'autre n'est lancé : ni T-0, ni copie.
- Le corps (vide) est gardé dans `16/u24-t/sonde.iR6kqJ/`, hors de git.
- **Écart du 18/12** (2026-12-18T10:36:09Z, date du dossier parent lue par `date -u -r`) : ce dossier a été effacé par la session, sans script, **sans annonce préalable** ni accord. Il contenait le corps vide (0 octet), le fichier vide des erreurs de curl et la sortie `-w` (80 octets : « 301 0 » et l'URL en `https://`, déjà au journal). Rien n'est perdu ; le journal de la sonde reste tel quel.

**Additif après la sonde** (les prédictions ci-dessus ne sont pas réécrites) : sont **caduques en l'état** la section « HTTP pour le téléchargement, HTTPS dans `sources.list` » (sa partie téléchargement), T-8 (sortie en HTTP), et dans la portée de l'envoi 1 la sortie du pod `prefetch` en port 80. Elles seront reprises en additif selon la voie choisie ([question](u24-t-voie-question.md)). Restent valables : le `sources.list` final en `https`, T-0 et toutes les prédictions de la construction (T-10 à T-20). Selon la voie, T-6 (témoin DNS) et le nombre de tâches peuvent changer.

## Voie « 443 avec certificats » : étape `ca` (prédictions du 18/12, à sec)

Voie choisie à 10:35:14Z le 18/12 ([question](u24-t-voie-question.md)). Cette étape est la **première sortie** de la voie : un seul `.deb`, `ca-certificates` de `noble-security`, lu **sans rien exécuter**. Le lot de certificats n'est **pas** bâti ici : sa fabrication sera dessinée à sec après la lecture du `.deb`, puis viendront la sonde de l'`apt-helper`, le ConfigMap et la politique, puis le banc, chacun avec sa question.

**Lectures locales, avant toute requête** (hors réseau) :
- **CA-1** : l'`InRelease` de `noble-security` du miroir de BE1 a le sha256 du relevé, lu dans `u24-be1-local.log` (ligne E1 `noble-security`), jamais recopié.
- **CA-2** : `gpgv`, avec `--homedir` neuf et les deux trousseaux de `16/u24-be1/trousseau/` en `--keyring`, donne **un** `VALIDSIG`. Son empreinte primaire figure dans `trousseau-empreintes.txt`. Seules les lignes `VALIDSIG`, `NO_PUBKEY`, `ERRSIG`, `BADSIG` et `EXP*`/`REV*` vont au journal.
- **CA-3** : le `Packages.xz` de `noble-security/main` a le sha256 et la taille que donne l'`InRelease`.
- **CA-4** : ce `Packages.xz` contient **une** entrée `ca-certificates`, version `20261130ubuntu0.24.04.1`, `Architecture: all`, taille 131 432, sha256 `6feae112…`. Les valeurs sont lues dans le fichier.
- **CA-4b** : la version de `noble/main` est plus basse (`dpkg --compare-versions` sur l'hôte, lecture seule). C'est donc celle de `noble-security` qu'apt retiendrait.

**Réseau, une requête** (`snapshot.ubuntu.com` seul, HTTPS) :
- **CA-5** : la requête porte sur `https://snapshot.ubuntu.com/ubuntu/20261210T000000Z/` suivi du `Filename` de l'entrée.
  - Options de curl : `curl -q -sS -4 --noproxy '*' --proto '=https' --max-time 120 -H 'User-Agent: releve-sante-poc'`, sans `-L`, entrée `/dev/null`. Le curl est celui de linuxbrew (8.24.0, OpenSSL 4.1.1).
  - Attendu : code 200, sans redirection, 131 432 octets, sha256 égal à CA-4, code de sortie de curl 0.
  - Précédent : les deux `.deb` de sbuild 0.85.7, le 14/12, en 200 sans redirection.
  - TLS est vérifié par ce curl. Il est compilé sans `ca-bundle` ni `ca-path`, donc il utilise le magasin par défaut de l'OpenSSL de linuxbrew, non lu plus loin.
  - Au moindre écart, arrêt : le fichier est gardé dans le cache, non lu.

**Lecture du `.deb`, sans exécution** (`dpkg-deb` de l'hôte : `-f`, `-c`, `-x` et `-e` vers des dossiers neufs ; aucun script de maintenance n'est lancé). **Rien du contrôle hors des trois champs** (ni `Maintainer:` ni adresse), **aucun nom de certificat ni contenu** n'est affiché ni journalisé : la liste de `-c` va dans un fichier du cache, et seuls les comptes vont au journal.
- **CA-6** : `dpkg-deb -f` sur `Package`, `Version` et `Architecture` donne `ca-certificates`, la version de CA-4 et `all`.
- **CA-7** : le `.deb` livre les certificats **un par un**, sous `./usr/share/ca-certificates/mozilla/`, au moins 100 fichiers `.crt` (nombre exact non prédit). Il livre aussi `./usr/sbin/update-ca-certificates`.
- **CA-8** : le `.deb` **ne livre pas** `./etc/ssl/certs/ca-certificates.crt` : le lot est fabriqué à l'installation.
- **CA-9** : le `postinst` existe et appelle `update-ca-certificates`. Il est lu par recherche de chaîne, jamais exécuté.
- **CA-10** : chaque `.crt` extrait contient **un** bloc `BEGIN CERTIFICATE`. Le nombre de blocs, compté sans afficher les fichiers, égale le nombre de fichiers.

**Lecture prévue des issues** (écrite avant le lancement) :
- Si **CA-8 tombe** (le lot est livré tel quel), ce fichier devient le candidat du lot, avec son sha256. Le dessin du lot se simplifie.
- Si **CA-7 ou CA-10 tombe**, le lot ne peut pas être bâti par simple concaténation. Le dessin repart d'une lecture de `update-ca-certificates`.
- Si **CA-1 à CA-4 tombent**, aucune requête ne part.

**Effets laissés** :
- le dossier `16/u24-ca/` : `.deb`, liste, extraction, contrôle et erreurs de curl. Ce sont des données de tiers, hors de git, gardées jusqu'au banc de T ;
- le journal `resultats/u24-t-ca.log`, qui porte codes, tailles, sommes et comptes, sans nom de certificat ni contenu.

Rien dans le cluster, ni dans Zot, ni dans les VM ; ni sudo, ni signature.

**Accord à demander** : « Télécharger le .deb (Reco.) », soit une requête vers `snapshot.ubuntu.com` en HTTPS (131 432 octets), reprises non comprises. « Pas maintenant » est l'autre choix. Le script (étape `ca` de `u24-t.sh`) s'écrit après l'accord, se commite, se relit, puis se lance.

**Accord** : « Télécharger le .deb (Reco.) », question à 2026-12-18T10:39:36Z, réponse à 2026-12-18T13:07:52Z (journal de la session) ; reprises non comprises. Étape `ca` écrite ensuite dans `u24-t.sh`.

**Avant le lancement** : script relu par le conseiller sur `a2b9d40e`. Essai hors réseau de CA-2 à 13:13:09Z (même commande `gpgv`, `--homedir` neuf dans le dossier temporaire de session, même filtre) : un `VALIDSIG`, aucun autre état, empreinte primaire présente au trousseau ; **CA-2 tenue d'avance**. Retouches ensuite, non relues : `gpgv` affiché sans uid, curl de linuxbrew et `Filename` contrôlés avant la requête. Les retouches de `d1e27feb` ont été relues après coup, sans correction ; la question de `ca` avait été posée avant cette relecture.

### Résultat de l'étape `ca` (2026-12-18T13:13:28Z à 13:13:29Z) : 34 cas, 0 écart

Journal : [`u24-t-ca.log`](u24-t-ca.log). Le script a été relu sur `a2b9d40e` et lancé sur `42b6aba0`, dont les retouches ne sont pas relues.

- **CA-1 à CA-4b tenues** : chaîne de l'`InRelease` de `noble-security` revérifiée (un `VALIDSIG`, clé primaire `F6ECB376…`). L'entrée `ca-certificates` est unique. La version de `noble/main` (`20240203`) est plus basse.
- **CA-5 tenue** : une requête, 200, sans redirection, 131 432 octets, sha256 `6feae112…` égal, code de sortie de curl 0. La seule requête est partie vers `snapshot.ubuntu.com`, par le curl de linuxbrew.
- **CA-6 à CA-10 tenues** : 149 entrées dans le `.deb`, dont **112 certificats** un par un sous `mozilla/`, chacun d'un seul bloc. Le `.deb` livre `update-ca-certificates`, **pas** le lot `/etc/ssl/certs/ca-certificates.crt`. Le `postinst` appelle `update-ca-certificates`.
- **Lecture écrite d'avance appliquée** : CA-8 tient, donc le lot est fabriqué à l'installation. Son dessin, à sec, part de la lecture de `update-ca-certificates` (ordre, sélection par `/etc/ca-certificates.conf`, fins de ligne) **sans l'exécuter**. Il dira comment bâtir le même lot hors chroot, avec un sha256 épinglé.
- Cache de tiers : `16/u24-ca/`, hors de git, gardé jusqu'au banc de T.

### Dessin du lot de certificats (18/12, à sec, après `ca`)

**Lectures locales** de `16/u24-ca/`, sans rien exécuter : `update-ca-certificates`, `postinst` et `config` du `.deb`.
- **`update-ca-certificates`** construit le lot dans l'ordre des lignes de `/etc/ca-certificates.conf`. Il ignore les lignes vides, celles qui commencent par `#` ou `!`, et les fichiers absents. Il ajoute chaque fichier en garantissant une fin de ligne (`sed -e '$a\'`). Les certificats de `/usr/local/share/ca-certificates` viennent ensuite, s'il y en a : le `.deb` n'en livre aucun.
- **À la première installation**, le `postinst` écrit ce fichier : un en-tête de commentaires, puis la liste de debconf passée par `sort | uniq -c`. `config` met en confiance chaque certificat ni exclu ni déjà connu quand `trust_new_crts` vaut `yes`, son défaut d'après `templates` (`Default: yes`). Cette liste est l'union de `find … -name '*.crt'` et de `CERTS_LIST` : **112 noms, le même ensemble que les fichiers livrés**.
- **Témoin sur le chroot trixie de la 06** (lecture seule) : 150 entrées dans `/etc/ca-certificates.conf`, aucune exclue, dans l'ordre des octets, égales aux fichiers présents. Le lot reconstruit par cet algorithme est **identique au bit près** au lot installé : 224 449 octets, sha256 `714d457d…`. Le tri est bien celui des octets : sur les 150 noms, 10 commencent par une minuscule, et l'ordre du fichier diffère d'un tri sans casse.

**Algorithme retenu** : tous les `.crt` de `usr/share/ca-certificates/*/`, triés par octets de leur chemin relatif, concaténés, avec une fin de ligne ajoutée à ceux qui n'en ont pas.

**Calcul à sec pour noble**, en mémoire, sans fichier écrit :
- 112 fichiers, aucun sans fin de ligne, aucun avec CR, un nom non ASCII.
- Lot de **167 431 octets**, sha256 `b918b8b1a591680e401da3b0d4226d6fad4dada17e1e0186520da2b4b9e88355`.
- Ce lot est **celui que fabriquerait une première installation** de ce `.deb` dans un chroot noble, sous deux hypothèses : un debconf par défaut, et une locale d'installation qui trie par octets (`C` ou `C.UTF-8` ; l'ordre vient du `sort` du `postinst`). Cette égalité n'est établie que par le témoin trixie, pas sur noble.
- **Portée** : `CaInfo` ne dépend ni de l'ordre ni de l'égalité avec une installation réelle. L'épingle est le sha256 calculé ici. LOT-3 rejoue le même algorithme : c'est un contrôle de non-régression, pas une preuve indépendante.

**Dessin pour T et P** :
- **Le lot** est bâti sur l'hôte par l'étape `lot` de `u24-t.sh`, hors réseau.
  - Avant toute chose, le `.deb` est revérifié : son sha256 est relu dans l'entrée de CA-4.
  - Il est extrait dans un dossier neuf.
  - Le lot est écrit dans `16/u24-ca/lot/ca-certificates.crt`. Son sha256 doit égaler celui de ce paragraphe, lu par le script dans ce fichier.
- **Dans le cluster**, ce qui suit sera nommé à la question du ConfigMap et de la politique :
  - un ConfigMap neuf de `builds`, clé `ca-certificates.crt`, environ 167 Ko, sous la limite de 1 Mio ;
  - un montage en lecture seule dans la copie de `prefetch-deb`, sur le modèle de `ca-poc` dans `preparer-builder` ;
  - avant `apt-helper`, la tâche vérifie le sha256 du fichier monté, puis passe `-o Acquire::https::CaInfo=<chemin monté>`.
- **Mise à jour** : le lot suit l'instantané de `noble-security`. Il change seulement si l'instantané change. Les scripts de pose et de rejeu de zéro le reconstruisent depuis le même `.deb`.

**Prédictions de l'étape `lot`** (hôte seul, hors réseau ; accord du 18/11 pour les lancements locaux) :
- **LOT-1** : le sha256 du `.deb` du cache égale celui de l'entrée de CA-4, relu dans `Packages.xz`, par le même chemin de vérification que `ca`.
- **LOT-2** : l'extraction neuve donne 112 `.crt`, le même ensemble que `CERTS_LIST` de `config`.
- **LOT-3** : le lot fait 167 431 octets, avec le sha256 de ce paragraphe.
- **LOT-4** : 112 blocs `BEGIN CERTIFICATE` dans le lot.
- **LOT-5** : `openssl x509 -noout` de l'hôte lit chaque bloc, un à la fois, comme un certificat X.509, sans erreur. Les erreurs vont dans le cache ; seuls les comptes vont au journal.
- **LOT-6** : le même calcul sur le chroot trixie de la 06, en lecture seule, redonne **les octets** du lot installé (comparaison au fichier, pas à une somme recopiée).

**Effets laissés** : `16/u24-ca/lot/` et le journal `resultats/u24-t-lot.log`, qui porte comptes, tailles et sommes, sans nom ni contenu. Ensuite, une question nommée pour la **sonde de l'`apt-helper`** de l'image avec ce lot, depuis l'hôte. Ses prédictions porteront un témoin négatif : un lot d'un seul certificat étranger à la chaîne du serveur doit faire échouer l'`apt-helper`.

**Relecture** : dessin relu par le conseiller après `4c89bdb1` ; corrigé ensuite (tri par octets mesuré, défaut de debconf lu, locale, portée, LOT-5 et LOT-6), corrections non relues.

### Résultat de l'étape `lot` (2026-12-18T13:24:01Z à 13:24:02Z) : 15 cas, 0 écart

Journal : [`u24-t-lot.log`](u24-t-lot.log). Le script a été relu sur `ce26690d` et lancé sur ce même commit. Python passe en UTF-8 sous `LC_ALL=C` (`1 utf-8`, lu avant le lancement).

- **LOT-1 tenue** : sha256 de l'`InRelease`, du `Packages.xz` et du `.deb` égaux. La signature n'est pas rejouée : la somme de l'`InRelease` est celle vérifiée par `gpgv` à l'étape `ca`.
- **LOT-2 à LOT-4 tenues** : 112 `.crt`, le même ensemble que `CERTS_LIST`. Le lot fait **167 431 octets**, sha256 `b918b8b1…`, égal au calcul à sec. Il contient 112 blocs complets.
- **LOT-5 tenue** : 112 blocs lus par `openssl x509 -noout` (OpenSSL 4.1.1 de linuxbrew), aucune erreur.
- **LOT-6 tenue** : sur le chroot trixie de la 06, la configuration (150 entrées) égale les fichiers triés par octets. Le lot reconstruit égale le lot installé, octet pour octet.
- Lot gardé dans `16/u24-ca/lot/ca-certificates.crt`, hors de git. Suite : prédictions de la sonde de l'`apt-helper` avec ce lot, puis leur question.

### Sonde de l'`apt-helper` avec le lot (étape `sonde443`, prédictions du 18/12, à sec)

**But** : avant tout objet dans le cluster, établir sur l'hôte que l'`apt-helper` de l'image (`b7521181`, couche `245c91b0`) télécharge en HTTPS avec le lot `b918b8b1` passé par `Acquire::https::CaInfo`, et qu'il **refuse** avec un lot étranger. Sans ce témoin négatif, un succès ne prouverait pas que le lot est lu.

**Mécanisme** (celui de BE1, sans sudo ni installation) :
- **Racine neuve.** Elle est extraite de la couche `245c91b0` par `unshare --map-auto --map-root-user tar -xf` sous `16/u24-t/sonde443/`, puis passée en mode 755. Le sha256 du blob est d'abord comparé à son nom.
- **Exécution.** `unshare --map-auto --map-root-user -m -p --fork`, **sans `-n`** : la sonde a besoin du réseau de l'hôte. Dans l'espace :
  - `/dev` est lié par `mount --rbind` ; `/proc` est monté ;
  - trois montages en lecture seule : le lot (`/ca/lot.crt`), le témoin étranger (`/ca/etranger.crt`) et le `resolv.conf` de l'hôte (résolveur local de systemd-resolved, `127.0.0.53`). Celui de la couche est vide.
- **Utilisateur de la commande** : `chroot --userspec=65532:65532`, avec `env -i PATH=… LC_ALL=C HOME=/tmp`. Ce sont l'UID et le `HOME` de la tâche `prefetch-deb` (`securityContext` et `env`).
- **Commande.** C'est celle de la tâche, sur une seule cible, avec un dossier de destination neuf par cas (`/tmp/sonde/SO-n/`) : `/usr/lib/apt/apt-helper -o Debug::NoLocking=1 -o Acquire::https::CaInfo=<lot> -o Acquire::https::AllowRedirect=false download-file <URL> /tmp/sonde/SO-n/<fichier> SHA256:<somme>`.
- **Redirections.** La chaîne `AllowRedirect` figure dans `methods/http` de la couche (`strings`, 18/12), avec le message « Redirection from %s to '%s' is forbidden ». Le nom complet de l'option, `Acquire::https::AllowRedirect`, n'est **pas éprouvé**. Mal nommée, elle serait ignorée sans message, et une redirection vers un autre hôte resterait possible. Précédents : les requêtes HTTPS des deux `.deb` de sbuild 0.85.7 (14/12) et de `ca` ont répondu en 200, sans redirection (la sonde HTTP du 14/12, elle, a répondu 301).
- **Reprises d'apt.** Pour respecter « reprises non comprises », la commande passe aussi `-o Acquire::Retries=0`. Cet ajout est fait **après l'accord** et restreint la sonde. La chaîne exacte n'apparaît pas seule dans `libapt-pkg.so.6.0.0` de la couche ; elle figure en suffixe de `Debug::Acquire::Retries`, à côté de `Acquire::Retries::Delay`. C'est probablement la fusion des chaînes par l'éditeur de liens ; l'option **n'est pas éprouvée**. Le défaut de cette version n'est pas lu.
- **Ce que le journal peut voir** : les lignes `Get`, `Ign` et `Err` d'apt portent l'URL **demandée**. Une redirection suivie n'y paraîtrait pas : le contrôle se nomme « URL demandée », et on vérifie une seule ligne par cas.
- **Lot étranger** : `08/pki/ca-poc.crt`, le certificat public de la CA du PoC. Il contient un bloc et aucune clé (`BEGIN CERTIFICATE` 1, `PRIVATE KEY` 0). Il est hors de toute chaîne d'Ubuntu.

**Prédictions**, avec arrêt au premier écart :

| N° | Cas | Attendu |
|---|---|---|
| SO-0 | Préparation, hors réseau | Sha256 de la couche égal à son nom ; lot égal au sha256 du journal de `lot` ; `etranger.crt` à un bloc. Dans l'espace, interfaces autres que `lo` présentes, `resolv.conf` vu avec `nameserver 127.0.0.53` |
| SO-1 | `InRelease` de `noble`, avec le lot | Code 0. Fichier au sha256 de E1 `noble` de `u24-be1-local.log` (`cdb2f31d…`), lu dans le journal, jamais recopié |
| SO-2 | Même URL, avec le lot étranger, vers `/tmp/sonde/SO-2/` | **Code non nul**, aucun fichier dans `SO-2/`. Message gardé dans le cache ; au journal, seul le compte des lignes contenant `Certificate verification failed` (au moins 1 ; la chaîne figure une fois dans `usr/lib/apt/methods/http` de la couche, lue le 18/12 par `strings`. La couche porte `libgnutls.so.30` et `libnss_dns.so.2`) |
| SO-3 | `.deb` de H (`gcc-x86-64-linux-gnu`), avec le lot | Code 0. Fichier au sha256 et à la taille des listes de L1, lus dans les fichiers |

**Sorties nommées** : **trois connexions HTTPS vers `snapshot.ubuntu.com`** (SO-1 à SO-3 ; SO-2 s'arrête à la négociation TLS). S'y ajoutent les requêtes DNS de ce nom par le résolveur de l'hôte. Reprises non comprises. Le `User-Agent` est celui d'apt, pas `releve-sante-poc`. Une redirection ne serait coupée que si `AllowRedirect` est bien nommée (point ci-dessus) : le nombre de connexions et l'hôte unique restent des prédictions.

**Lecture prévue des issues** :
- **SO-1 tombe** sur une erreur de certificat : le lot ne suffit pas à la pile TLS de l'image. Arrêt, dessin à revoir.
- **SO-2 réussit** : `CaInfo` n'est pas lu, ou un autre magasin est utilisé. Arrêt : la voie « 443 avec certificats » n'est pas établie.
- **5xx ou délai** : pas de reprise, question.
- **Tout tient** : la question du ConfigMap et de la politique vient ensuite. Elle nommera le sélecteur. `toFQDNs` est exclu (`l7Proxy: false`, décision du propriétaire, brique 03 F2 et `08-trust-plane/cilium/valeurs.yaml` ligne 31). Le 443 ne se restreint donc que par sélecteur de pod (`tekton.dev/task: prefetch-deb` en service, ou une étiquette propre à la copie noble), pas par nom.

**Effets laissés** :
- `16/u24-t/sonde443/` (racine, fichiers téléchargés, messages), données de tiers hors de git, gardées jusqu'au banc ;
- le journal `resultats/u24-t-sonde443.log` : codes, sommes, tailles et comptes, sans message brut ni nom de certificat.

Rien dans le cluster, ni dans Zot, ni dans les VM ; ni sudo, ni installation, ni signature.

**Essai hors réseau du mécanisme** (2026-12-18T13:44:29Z à 13:44:30Z), avec `-n` : aucune requête possible, accord du 18/11. Script de session, hors du dépôt.
- Racine extraite sous `16/u24-t/essai443/` (84 Mo), couche `245c91b0` conforme.
- Les trois montages en lecture seule passent : le lot, le témoin étranger, et le `resolv.conf` de l'hôte, venu de `/run`.
- Interfaces : `lo` seule. `id` sous `--userspec` : 65532 65532. Les deux lots et le `resolv.conf`, lus sous cet UID, sont égaux en octets aux fichiers de l'hôte.
- `apt-helper` (même options, `AllowRedirect` compris) sur `file:///ca/lot.crt` : code 0. La méthode `file` pose un **lien symbolique** vers la source au lieu de copier ; c'est propre à `file://`, sans portée pour HTTPS.
- Le dossier d'essai a été effacé après annonce, à 13:44:44Z, par `find … -delete` sous `unshare`.

**Accord à demander** : « Lancer la sonde (Reco.) », soit trois connexions HTTPS vers `snapshot.ubuntu.com` depuis l'hôte, reprises non comprises ; « Pas maintenant » est l'autre choix. Le script (étape `sonde443` de `u24-t.sh`) s'écrit après l'accord, se commite, se relit, puis se lance.

**Accord** : « Lancer la sonde (Reco.) », question à 2026-12-18T13:45:25Z, réponse à 2026-12-18T13:46:51Z (journal de la session) ; reprises non comprises. Étape `sonde443` écrite ensuite.

**Relecture** : prédictions relues par le conseiller après `52f60de7` ; retouches ensuite (dossiers par cas, `AllowRedirect` lu et non éprouvé, `User-Agent`, essai hors réseau), non relues.

### Résultat de la sonde 443 (2026-12-18T13:50:44Z à 13:50:49Z) : 27 cas, 0 écart

Journal : [`u24-t-sonde443.log`](u24-t-sonde443.log). Le script a été relu sur `f70da7d7` et lancé sur `e19645da`, dont les retouches (`Acquire::Retries=0`, contrôle « URL demandée ») ne sont pas relues.

- **SO-0 tenue** : couche, lot et témoin étranger conformes.
- **SO-1 tenue** : `InRelease` de `noble` téléchargé en HTTPS avec le lot, code 0, sha256 `cdb2f31d…` égal à E1.
- **SO-2 tenue (témoin négatif)** : avec `ca-poc.crt`, code non nul, aucun fichier écrit, « Certificate verification failed » dans le message. **Le lot passé par `CaInfo` est donc bien celui qu'apt utilise.**
- **SO-3 tenue** : `.deb` de H en HTTPS avec le lot, code 0, sha256 et taille égaux aux listes.
- Dans chaque cas : réseau de l'hôte, UID 65532, `resolv.conf` de l'hôte, une seule ligne d'apt, URL demandée sur `snapshot.ubuntu.com`. Une redirection suivie n'y paraîtrait pas, et `AllowRedirect` comme `Retries` restent non éprouvées.
- Trois connexions HTTPS sont parties, vers `snapshot.ubuntu.com` seul pour les URL demandées. Messages d'apt et racine gardés dans `16/u24-t/sonde443/`, hors de git.
- **Suite** : la question du ConfigMap du lot et de la politique `prefetch-deb-sortie` en 443. Le 443 ne peut se restreindre que par sélecteur de pod (`toFQDNs` est exclu). Elle sera préparée à sec avec ses prédictions, puis posée seule.

### Pose de la sortie 443 (prédictions du 18/12, à sec)

Forme choisie : « Sélecteur noble (Reco.) », le 18/12 à 14:39:01Z ([question](u24-t-politique-question.md)).

**Ce qui est écrit** (`8da315e3`) :
- la politique [`ubuntu2404/politiques/prefetch-deb-noble-sortie.yaml`](../ubuntu2404/politiques/prefetch-deb-noble-sortie.yaml) : `matchLabels` `tekton.dev/task: prefetch-deb` et `tekton.dev/pipelineTask: prefetch-noble`, adresses publiques en 443 ;
- dans `08c-durcissement/sortie-builds.sh`, les étapes `noble_sec`, `noble_appliquer`, `noble_temoins` et `noble_retirer`, plus deux lignes dans `rejeu`, sans le ConfigMap.

**`noble_sec`, joué sur l'hôte** (2026-12-18T14:42:23Z, journal [`08c/resultats/sortie-noble_sec.log`](../../08c-durcissement/resultats/sortie-noble_sec.log)), sans aucun `KO` :
- le lot du cache est conforme et fait moins de 1 Mio ;
- les neuf politiques du dépôt sont lues, et tous les invariants existants tiennent tels quels ;
- le pod de noble est retenu par `prefetch-deb-noble-sortie` et `prefetch-deb-sortie`, celui de bookworm par `prefetch-deb-sortie` seule, et un pod au seul `pipelineTask` par `builds-sans-internet` seule ;
- deux contre-épreuves :
  - sans `tekton.dev/task`, la politique noble est signalée sous le refus ;
  - sans la politique noble, le pod de noble n'a que la sortie du deb.

**Lectures après relecture** :
- `08-trust-plane/cilium/valeurs.yaml` ne porte **aucun filtre `labels:`**. Cilium garde son filtre d'identité par défaut, et `tekton.dev/task`, du même préfixe que `tekton.dev/pipelineTask`, sélectionne déjà les pods en service. Que `pipelineTask` entre dans l'identité reste une prédiction, tenue par PS-0 (lecture de `cilium-config`) puis par PS-6.
- `lancer` et `chrono` (`08-trust-plane/commun.sh`) n'écrivent que des fichiers locaux : `noble_sec` n'a rien joint. Il a tourné sur `8da315e3`, non relu à ce moment.
- `etape_prealables` exige `builds-sans-internet` absente : elle tomberait aujourd'hui. Une étape de lecture seule, `noble_etat`, la remplace.

**PS-0, `noble_etat`** (cluster, lecture seule, lancée **seule** d'abord). Le cluster n'a pas été relu depuis le redémarrage de l'hôte (15/12). Attendu :
- image des agents Cilium affichée ;
- clé `labels` absente de `cilium-config` ;
- `NotIn` à quatre labels ;
- politique noble, ConfigMap et pods `sortie-noble-*` absents.

Si le cluster ne répond pas, rien d'autre ne part, et aucune action n'est faite sur les VM.

**Prédictions de `noble_appliquer`** (cluster, accord) :

| N° | Attendu |
|---|---|
| PS-1 | Le lot est égal au journal de `lot`. Le `NotIn` de `builds-sans-internet` porte les quatre labels en service. La politique noble et le ConfigMap `ca-snapshot-ubuntu` sont absents |
| PS-2 | Le ConfigMap (`--server-side`) et la politique sont admis en `--dry-run=server` |
| PS-3 | Le ConfigMap est posé. Le sha256 de la clé `ca-certificates.crt` relue égale `b918b8b1…` (le lot est ASCII, 0 octet hors ASCII, mesuré) |
| PS-4 | La politique est posée, `Valid` à `True` sous 60 s. Le `NotIn` est inchangé |
| PS-5 | Invariants rpm, M1b et noble tenus **dans le cluster**, comme au dépôt |

**Prédictions de `noble_temoins`** (cluster, accord) : trois pods runc `outils-prefetch` (UID 65532, zone `build`, lot monté depuis le ConfigMap sous `/etc/ca-ubuntu`). Le python fait un `HEAD` vers `snapshot.ubuntu.com`, avec `http.client` : aucune redirection suivie.

| N° | Pod (étiquettes) | 443 (TLS vérifié par le lot) | 80 |
|---|---|---|---|
| PS-6 | `prefetch-deb` + `prefetch-noble` | joint, HTTP 200 | joint, HTTP 301 |
| PS-7 | `prefetch-deb` seule | refusé | joint, HTTP 301 |
| PS-8 | aucune | refusé | refusé |

- **PS-9** : dans le pod de noble, le lot monté a le sha256 `b918b8b1…`.
- PS-6 est aussi la **première preuve dans le cluster** que l'étiquette `tekton.dev/pipelineTask` suffit au sélecteur. Ici, c'est un pod posé à la main ; le passage de l'étiquette du TaskRun au pod reste à tenir par B.

**Sorties nommées** :
- au plus **trois requêtes `HEAD` vers `snapshot.ubuntu.com`** depuis le cluster, avec le `User-Agent` `releve-sante-poc` : 443 et 80 du pod de noble, 80 du pod `prefetch-deb` seul. Les autres tentatives sont coupées par Cilium. Si une politique ne tient pas, il peut y en avoir jusqu'à six ;
- les requêtes DNS par `kube-dns` ;
- le tirage de `outils-prefetch` depuis Zot par les nœuds (précédent : témoins de la 08c).

Reprises non comprises.

**Lecture prévue des issues** :
- PS-6 refusé en 443 : sélecteur ou addition des politiques à revoir. On ne retire rien sans question.
- PS-7 joint en 443 : la politique s'applique trop large. On retire par `noble_retirer`, sur une question.
- 5xx de `snapshot.ubuntu.com` : pas de reprise, question.

**Effets laissés** :
- dans `builds` : le ConfigMap `ca-snapshot-ubuntu` et la politique `prefetch-deb-noble-sortie`, gardés pour le banc de T ;
- les pods témoins sont supprimés ;
- les journaux `08c/resultats/sortie-noble_appliquer.log` et `sortie-noble_temoins.log`.

**Écart rappelé** : le ConfigMap n'entre pas au rejeu de zéro.

**Relecture** : prédictions et script relus par le conseiller sur `6caf6599` ; retouches ensuite (`noble_etat`, suppression d'un témoin non prêt, `--ignore-not-found` dans `noble_retirer`, lectures de Cilium et de `lancer`), non relues.

**Accord à demander** : « Poser et témoins (Reco.) », soit `noble_etat` seule, puis `noble_appliquer`, puis `noble_temoins`, chacune seulement si la précédente tient. Reprises et `noble_retirer` non compris. Un pod témoin qui n'est pas prêt sous 180 s est supprimé (`--ignore-not-found`). « Pas maintenant » est l'autre choix.

### Pose de la sortie 443 : passage 1 arrêté à PS-0 (2026-12-18T14:48:26Z à 14:50:16Z)

Accord « Poser et témoins (Reco.) » : question à 2026-12-18T14:46:02Z, réponse à 2026-12-18T14:48:14Z (journal de la session). Le script a été lancé sur `486f1f31`, dont les retouches ne sont pas relues.

- **`noble_etat` tombe dès sa première commande.** L'API du nœud de contrôle ne répond pas : `no route to host`, puis `i/o timeout`, pendant environ 110 s. Journal renommé [`08c/resultats/sortie-noble_etat-passage1.log`](../../08c-durcissement/resultats/sortie-noble_etat-passage1.log).
- **Lecture prévue appliquée** : rien d'autre n'est parti. Ni `noble_appliquer`, ni témoins, ni action sur les VM. Le cluster n'avait pas été relu depuis le redémarrage de l'hôte (15/12, `uptime -s`). Que les VM soient arrêtées est **probable, pas établi** : aucune lecture des VM n'a été faite.
- La relance de `noble_etat` est une reprise : elle demande une question, après la remise en route des VM.

### Remise en route des VM : libvirtd en panne depuis le 15/12 (lu le 18/12, 14:51Z à 14:54Z)

Le propriétaire a répondu « Démarre-les toi » à 2026-12-18T14:51:02Z (journal de la session). Cet accord couvre les VM du cluster, lues dans le tableau `IP` de `08-trust-plane/commun.sh` : `sc-confiance`, `sc-build` et `sc-stockage`. Il ne couvre ni `sc-replay` (arrêtée exprès le 10/12), ni `sc-worm`, ni aucune VM hors du PoC.

- `virsh -c qemu:///system list --all` (14:51:08Z) **reste bloqué**. Je l'ai arrêté, ainsi qu'un second `virsh version` lancé ensuite.
- `journalctl -u libvirtd` : aux trois démarrages lus, depuis le 15/12 à 16:02:36 (heure locale), libvirtd s'arrête sur « erreur de syntaxe dans le fichier de configuration : /etc/libvirt/qemu.conf : 529 : chaîne sans fin ». Le pilote QEMU n'est pas chargé. C'est le cas aussi au démarrage qui a suivi le redémarrage de l'hôte (15/12, 16:05:30 heure locale).
- **Origine lue**, sans en savoir plus :
  - le 15/12, l'hôte est mis à niveau vers une nouvelle version de la distribution (`/var/log/dist-upgrade/main.log`, 15:40 à 16:04 heure locale) ;
  - libvirt passe de 12.0.0-1ubuntu5.7 à 12.6.0-1ubuntu4 (`dpkg.log`) ;
  - à 15:58:55, `conffile /etc/libvirt/qemu.conf install` ;
  - le fichier porte la date 15:59:06, avec 45 899 octets ;
  - l'ancien fichier est gardé en `qemu.conf.dpkg-old` (2025-10-14, 45 401 octets).
- `qemu.conf` est en `root 0600` : la ligne 529 n'est **pas lisible sans sudo**. Le `.deb` n'est pas dans le cache d'apt. Somme attendue par dpkg : md5 `24896848…`, non comparée.
- **libvirtd redémarre en boucle**, par activation de ses sockets. On compte 1 534 démarrages entre 10:00 et 15:50 (heure locale) le 18/12, et 29 entre 15:50 et 15:51:07, juste avant mon premier `virsh`. La boucle existait donc avant mes commandes. Mes deux `virsh` n'ont été que deux connexions de plus.
- **Aucun processus `qemu-system`** (`pgrep -c`, 0 à 14:55:49Z) : aucune VM ne tourne sur l'hôte.
- Le réseau `okd-net` montre que libvirt sert aussi d'autres VM que celles du PoC : la panne touche l'hôte, hors du projet.
- **Cause non établie** : le fichier est daté 11 s après le `conffile install`, et rien ne dit si c'est celui du paquet ou un fichier retouché ensuite. Le `.dpkg-old` portait des réglages locaux. Aucune correction n'est proposée sans lecture.
- **Rien n'est changé** sur l'hôte ni sur les VM, à part deux connexions de `virsh` arrêtées. La correction demande sudo et une modification de la configuration de l'hôte : c'est une question au propriétaire.

### Cause de la panne de libvirtd (lecture avec sudo, 18/12)

Le propriétaire a demandé de regarder pourquoi et comment rétablir. J'ai lancé une lecture seule dans son terminal, avec son mot de passe sudo. Le script masquait les lignes `password`, `passwd` et `secret` ; aucune ne s'est trouvée parmi les lignes actives.

- **Ligne 529 du fichier actuel** : `security_driver = "none` ; il manque le guillemet fermant. Dans l'ancien fichier (`.dpkg-old`), la même ligne vaut `security_driver = "none"`.
- **md5** : fichier actuel `80f3113c…`, ancien `40a9f93b…` ; dpkg attend `24896848…` pour le fichier du paquet. C'est compatible avec le fichier du paquet 12.6.0 où le réglage local aurait été remis en ligne 529 et mal recopié. Ce n'est pas prouvé : je n'ai comparé qu'à l'ancien fichier, pas au fichier du paquet.
- **Diff ancien → actuel** :
  - cette ligne 529 ;
  - des commentaires du paquet (fautes corrigées, `backup_port_*` et `qemu_vnc` ajoutés, deux exemples retirés).
  - Les seuls réglages actifs sont `security_driver` et `swtpm_user`/`swtpm_group`, identiques dans les deux fichiers.
- **Qui a écrit le guillemet manquant** : non établi. C'est arrivé 11 s après le `conffile install`.
- **Écart** : le script lu sous sudo (`lire-qemu-conf.sh`, dans le scratchpad de la session) n'était ni commité ni relu avant d'être lancé. Il a lu plus que les trois lectures prévues : les lignes 515 à 540 et les réglages actifs des deux fichiers. Le script et sa sortie restent dans le scratchpad, hors de git, et seront effacés après la réparation.
- **Démarrage automatique** (lu sans sudo) :
  - `/etc/libvirt/qemu/autostart/` n'existe pas : aucune VM ne démarrera seule quand libvirtd sera réparé.
  - Réseaux en démarrage automatique : `default` et un réseau hors PoC. `supply-chain-poc` n'en fait **pas** partie : il faudra le démarrer avant les VM.
  - Domaines définis : `sc-build`, `sc-confiance`, `sc-stockage`, `sc-replay` et une VM hors PoC.
- **Correction proposée** : remettre le guillemet en ligne 529, en gardant une copie du fichier, puis redémarrer libvirtd. `security_driver = "none"` (aucun confinement AppArmor des VM) était le réglage d'avant ; il n'est pas changé.

**Prédictions de la correction** :
- C-1 : après le `sed` ancré, la ligne 529 vaut `security_driver = "none"`, et la copie datée existe.
- C-2 : après le redémarrage, `systemctl is-active libvirtd` rend `active` et la boucle s'arrête : plus d'erreur de syntaxe dans le journal.
- C-3 : `timeout 20 virsh -c qemu:///system list --all` répond, sans VM en marche.
- Si libvirt 12.6 échoue autrement, c'est l'arrêt et une question.
- L'arrêt des VM le 15/12 a pu être brutal (libvirtd était déjà en panne à 16:02:36, heure locale) : ce point n'est pas lu.
- Le démarrage du réseau `supply-chain-poc` et des trois VM, puis la reprise de `noble_etat`, ne font pas partie de cette correction. Précédent connu : l'observateur des Events d'Alloy peut rester muet si Alloy démarre avant l'API (08c).

### Réparation de libvirtd et redémarrage des VM (18/12)

- **Correction faite par le propriétaire** (réponse « c'est corrigé »). `qemu.conf` fait maintenant 45 900 octets (+1) et porte la date du 18/12 à 16:03:31, heure locale. Sa copie de sauvegarde n'a pas été lue.
- **C-2 tenue** : libvirtd est `active` depuis 16:03:32 (heure locale), sans erreur de syntaxe ensuite. Trois erreurs internes à 16:03:33 (« impossible de trouver l'heure de début pour le pid ») visent des clients déjà partis, dont mes deux `virsh` arrêtés.
- **C-3 tenue** : `virsh list --all` répond, avec cinq domaines fermés.
- **Démarrage** (accord « Démarre-les toi ») : réseau `supply-chain-poc`, puis `sc-stockage`, `sc-confiance` et `sc-build`, de 15:03:59Z à 15:04:01Z. Rien d'autre : `sc-replay` et la VM hors PoC restent fermées.
  - Une première tentative à 15:03:52Z n'a rien lancé (variable non découpée par zsh).
- **Ce qui répond** (TCP depuis l'hôte) : Zot à 15:04:18Z, l'API à 15:04:38Z. Les trois VM ont leur bail DHCP.
- **Non lus** : l'état des nœuds, des pods et d'Alloy. Précédent de la 08c : l'observateur des Events d'Alloy peut rester muet après un démarrage.
- Les deux fichiers du scratchpad (script et sortie de la lecture sous sudo) sont effacés, comme annoncé.
- **Suite** : relancer `noble_etat` est une reprise, à demander.

### Pose de la sortie 443 : passage 2 (2026-12-18T15:06:06Z à 15:08:07Z)

Relance accordée (« Relance (Reco.) », réponse à 2026-12-18T15:06:03Z), sur `159aba80`. La correction de `qemu.conf` (« c'est corrigé ») a été annoncée à 2026-12-18T15:03:40Z.

- **PS-0 tenue** (`noble_etat`, 15:06:06Z) : Cilium v1.20.4, sans clé `labels` (filtre d'identité) ; `NotIn` à quatre labels ; politique noble, ConfigMap et pods témoins absents.
- **PS-1 à PS-5 tenues** (`noble_appliquer`, 15:06:12Z, 0 KO) :
  - ConfigMap `ca-snapshot-ubuntu` posé, avec un sha256 relu de `b918b8b1…` ;
  - `prefetch-deb-noble-sortie` posée, `Valid` à `True`, `NotIn` inchangé ;
  - invariants rpm, M1b et noble tenus dans le cluster.
  - Le cluster porte 11 politiques dans `builds`, deux de plus que le dépôt de la 08c : `builder-sans-sortie` et `construction-deb-sans-sortie`. Elles ne changent aucun invariant.
- **`noble_temoins`** (15:06:18Z à 15:08:07Z, 7 OK sur 7, journal [`08c/resultats/sortie-noble_temoins-passage1.log`](../../08c-durcissement/resultats/sortie-noble_temoins-passage1.log), renommé avant la reprise) :
  - **PS-6 tenue** : le pod de noble a le 443 joint (HTTP 200, TLS vérifié par le lot) et le 80 joint (HTTP 301). C'est la première preuve dans le cluster que le sélecteur `pipelineTask` retient le pod.
  - **PS-9 tenue** : lot monté à `b918b8b1…` dans les trois pods.
  - **PS-8 tenue** : sans étiquette, le DNS résout, puis le 443 et le 80 sont refusés à la connexion (`OSError`).
  - **PS-7 à moitié** :
    - le 80 est joint (HTTP 301) ;
    - **le refus en 443 ne prouve rien** : la résolution DNS de ce pod a échoué (`gaierror`) au premier essai, pour une cause non établie, et le 443 est tombé sur le même `gaierror`. Le 80, essayé ensuite, a résolu ;
    - le contrôle acceptait tout « refusé », quelle qu'en soit la cause. C'est un défaut du script, que les 7 OK masquaient.
  - Les trois pods sont supprimés ; le dernier était encore en suppression à la fin et a disparu à 15:08:49Z.
- **Correction du script** (relue sur `fe6ff068`, retouches non relues) :
  - le python attend le DNS, au plus 6 essais à 5 s d'écart, en n'interrogeant que `kube-dns`, et affiche le numéro de l'essai ;
  - un `gaierror` sur un port s'écrit « non résolu », jamais « refusé » ; le contrôle ne trouve alors rien et tombe ;
  - les trois pods doivent avoir un DNS résolu.
  - **Contre-épreuve hors cluster** sur les lignes du passage 2 : le DNS du pod `prefetch-deb` seul rend `échec`, et une ligne « non résolu » ne donne rien au contrôle : les deux tombent, comme attendu. Le python est validé par `ast`.
  - **Classe attendue** pour un refus par Cilium : `OSError` ou `TimeoutError`, comme pour le pod sans étiquette. Les journaux précédents de la 08c, faits avec `urllib`, portent `URLError` ou `TimeoutExpired`.
- Le `@` de `sortie-noble_etat.log` est celui du digest de l'image Cilium (`@sha256:`), pas une adresse.
- **Effets laissés** : le ConfigMap et la politique noble restent en service, comme prévu.
- **Reste à tenir** : le refus en 443 du pod `prefetch-deb` seul. Relancer `noble_temoins` est une reprise, à demander.

### Témoins de la sortie 443 : passage 3, et état du cluster (2026-12-18T15:24:20Z à 15:26:45Z)

Accord « Relance témoins (Reco.) » : lectures du cluster en comptes, `noble_temoins` sur `f95a7199`, puis un compte dans Grafana.

**Lectures du cluster** (15:24:20Z, comptes) :
- les 3 nœuds sont `Ready`, les 3 agents Cilium et les 2 CoreDNS sont prêts ;
- **pods non prêts, 23** :

| Espace | Nombre | État |
|---|---|---|
| `scan` | 9 | `Init:Error` |
| `declencheurs` | 6 | `Error` |
| `horodatage` | 3 | `Init:Error` |
| `horodatage` | 1 | `Init:0/1` |
| `builds` | 1 | `Error` |
| `tekton-chains` | 1 | `Unknown` (seul pod de l'espace) |
| `tsa` | 1 | `Unknown` (seul pod de l'espace) |
| `openbao` | 1 | `Running` mais pas prêt (scellé ? non lu) |

- aucun pod dont l'image nomme Alloy. Alloy tourne sans doute sur les VM, hors des pods : `loki.source.journal.journal` est un nom de composant d'Alloy, et la procédure de redémarrage relance « Alloy de sc-stockage ».

**`noble_temoins`** (15:24:41Z à 15:26:01Z, **10 OK sur 10**, journal [`08c/resultats/sortie-noble_temoins.log`](../../08c-durcissement/resultats/sortie-noble_temoins.log)) :
- les trois pods résolvent `snapshot.ubuntu.com` au premier essai ;
- **PS-6** : le pod de noble joint le 443 (HTTP 200) et le 80 (HTTP 301) ;
- **PS-7 tenue** : le pod `prefetch-deb` seul est refusé en 443 à la connexion (`OSError`) et joint le 80 (HTTP 301) ;
- **PS-8** : sans étiquette, le 443 et le 80 sont refusés (`OSError`) ;
- **PS-9** : le lot est monté à `b918b8b1…`.
- **Les prédictions PS-0 à PS-9 sont toutes tenues.** La sortie 443 de noble est en service.

**Grafana** (compte auditeur, comptes seuls, 15:26:35Z et 15:26:45Z) :
- 30 min : 35 300 lignes, toutes sous un seul `job`, `loki.source.journal.journal` (10 min : 11 436) ;
- **0 ligne** ne nomme `prefetch-deb-noble-sortie` ni `ca-snapshot-ubuntu` ;
- 80 h : 65 549 lignes, toutes sous ce même `job`. Les flux nommés par les scripts (`fichiers`, `evenements-k8s`, `chains`, `alloy`) n'y figurent pas.
- **Correction après relecture (sur `f5ddf705`)** : ces comptes **ne mesurent pas l'audit**. Le sélecteur `{job=~".+"}` est aveugle aux flux étiquetés `source` (précédent de la 17). L'audit de l'API se lit sous `{noeud="sc-confiance", source="audit-k8s"}` (précédent dans les scripts). `fichiers`, `evenements-k8s` et `chains` sont des jobs de Prometheus, pas des flux de Loki. « Pose absente de Grafana » est donc **non lu**, et le message du commit `f5ddf705` est faux sur ce point. Le recompte avec le bon sélecteur est une reprise, à demander.
- **Écarts** :
  - l'accord nommait la lecture des nœuds, de Cilium et de CoreDNS ; j'ai aussi lu l'état de tous les pods, leurs images et trois espaces ;
  - il nommait un compte dans Grafana ; j'en ai fait six, dont un sur 80 h ;
  - la copie de la sortie des témoins dans le scratchpad a été effacée sans annonce ;
  - l'accord « Relance témoins (Reco.) » : question à 2026-12-18T15:11:57Z, réponse à 2026-12-18T15:24:14Z (journal de la session) ;
  - le journal des témoins compte 0 `@`.

**Classement des pods non prêts** :
- **Services** : OpenBao (prêt seulement une fois descellé, selon `08c/durcissement.sh` l.487 ; scellé, non lu), Chains, TSA, et le `Init:0/1` de `horodatage`.
- **Non classés** : les autres pods en erreur. Ce peuvent être des pods finis (TaskRuns, passages planifiés) tués par l'arrêt.
- Le projet a une procédure de reprise après redémarrage : `08-trust-plane/redemarrer.sh`. Elle arrête proprement puis redémarre les VM, descelle OpenBao, recrée les pods du TSA et de Chains, relance Alloy de `sc-stockage` (remède b1 des Events) et vérifie les CronJobs.

**À décider** : la suite de T (le banc signe par Chains) dépend de cette reprise. La préparation à sec des tâches et pipelines `prefetch-noble` n'en dépend pas.

### État du cluster et audit de la pose (2026-12-18T15:39:34Z à 15:39:49Z)

Accord « Lire l'état (Reco.) », en lecture seule.

**Charges** (15:39:34Z) : 19 Deployments, 1 StatefulSet, 1 DaemonSet. Seules trois ne sont pas prêtes :
- `tekton-chains/tekton-chains-controller` 0/1 ;
- `tsa/timestamp-authority` 0/1 ;
- `openbao/openbao` 0/1.

Les pods `Error` et `Init:Error` des autres espaces ne sont pas classés : ni leurs propriétaires ni leurs dates n'ont été lus. Ce sont probablement des passages planifiés (`horodatage`, `scan`) qui échouent sur leur conteneur `identifiants` tant qu'OpenBao est scellé (précédent : README de la 08c, l.879), et non des restes de l'arrêt.

**OpenBao** (`bao status`, sans jeton, 15:39:40Z) : `initialized` true, **`sealed` true**, seuil 1 sur 1, progression 0, version 2.7.2, raft. Les pods de Chains et de la TSA datent du 01/12 et attendent le descellement. C'est ce que décrivent `openbao.sh` (`deverrouiller`) et `redemarrer.sh`, l.147 à 160.

**Audit de la pose dans Grafana** (sélecteur `{noeud="sc-confiance", source="audit-k8s"}`, 1 h, 15:39:49Z) :
- 17 627 lignes d'audit ;
- **9** nomment `prefetch-deb-noble-sortie`, **15** `ca-snapshot-ubuntu`, **48** `sortie-noble-deb` ;
- 209 767 lignes toutes sources (`{source=~".+"}`).
- **La pose est consultable dans Grafana.** Le constat « non lu » de la note précédente est levé.

**Réparation possible** (non faite) : `mise run confiance:openbao -- deverrouiller controle`, puis recréer les pods de la TSA et de Chains comme `redemarrer.sh` l.151 et 158, puis lancer le témoin de la TSA. Avant, renommer les journaux `openbao-deverrouiller.log` et `openbao-controle.log` en `-avant-16-noble.log`. L'autre voie est `redemarrer.sh` en entier, qui arrête aussi les VM proprement et vérifie Kata, les CronJobs et Alloy.

### Reprise d'OpenBao, de la TSA et de Chains : préparée à sec (18/12)

**Écarts de la lecture d'état** :
- au-delà des compteurs nommés, j'ai lu les pods de Chains et de la TSA (nom, nœud, création) et fait un `exec` de `bao status` dans `openbao-0` ;
- l'accord « Lire l'état (Reco.) » a été reçu après la question de 15:26Z ; heure non relevée dans le journal de la session.

**Lectures locales** :
- `openbao.sh` :
  - `deverrouiller` appelle `desceller` : la clé, lue dans un fichier 0600, passe par l'entrée standard de `bao write sys/unseal key=-`, puis le script attend que le pod soit prêt ;
  - `controle` compare la clé publique `chains` au témoin du 01/12 (fichiers datés du 01/12 à 16:17, heure locale) et vérifie la signature témoin avec `openssl` sur l'hôte. Il ne signe rien.
- `tsa.sh temoin` applique `tsa/horodatage.yaml`, lance un pod d'outils dans l'espace `horodatage`, demande **un jeton d'horodatage** (une signature de la TSA) et le vérifie sur l'hôte.
- `commun.sh` : `RESULTATS=<dossier>` reçoit les journaux de `lancer` et `chrono.tsv`, si bien qu'aucun journal de la 08 n'est écrasé.
- **Ce que la voie courte saute**, par rapport à `redemarrer.sh` : l'arrêt propre des VM, la relance d'Alloy sur `sc-stockage` par ssh (remède b1 des Events), Cilium, Zot et Forgejo, Kyverno avant le reste, Tekton et l'EventListener, un passage réussi des CronJobs, Kata et la mesure réseau. `redemarrer.sh` n'est pas proposé : il arrête les VM, et son `APP_DIGEST` (`3a7ca1b1`, « hors rejeu ») n'est probablement plus celui en service.

**Script** : [`u24-reprise-openbao.sh`](../u24-reprise-openbao.sh) (shellcheck OK). Journal `resultats/u24-reprise-openbao.log` ; journaux de la 08 dans `resultats/u24-reprise/`.

**Prédictions** :
- RP-1 : `sealed` passe à `false`, et `openbao-0` est prêt.
- RP-2 : `controle` donne trois OK : même clé publique, version 1 non exportable, signature témoin vérifiée.
- RP-3 : la TSA est 1/1 sous 180 s.
- RP-4 : Chains est 1/1 sous 180 s.
- RP-5 : le témoin de la TSA tient : jeton signé, vérifié sur l'hôte.
- RP-6 : plus aucune charge non prête.
- Les passages planifiés suivants devraient réussir. Les pods en erreur restent en place, rien n'est supprimé.
- Arrêt et question si la clé diffère, si un pod n'est pas prêt sous 180 s ou si le descellement échoue.

**Hors de l'accord à demander** : Alloy (ssh sur une VM), Kata, Kyverno, les CronJobs (en lecture) et toute reprise.

### Reprise d'OpenBao, de la TSA et de Chains : faite (2026-12-18T15:49:29Z à 15:49:45Z)

Accord « Desceller (Reco.) ». Lancé sur `cd0b5f46`, dont les retouches ne sont pas relues. Journaux : [`u24-reprise-openbao.log`](u24-reprise-openbao.log) et le dossier [`u24-reprise/`](u24-reprise/) (journaux de la 08, dont aucun n'est écrasé).

- **Écart** : deux premières tentatives ont échoué tout de suite (« Permission denied » : script en mode 664 lancé sans `bash`), sans rien exécuter ni écrire. La ligne d'usage du script est corrigée.
- **RP-1 tenue** : descellé (`sealed` false, seuil 1 sur 1), pod prêt à 15:49:32Z.
- **RP-2 tenue** : même clé publique `chains` (empreinte `815d0fbe…`), version 1, non exportable ; la signature témoin du 01/12 est vérifiée avec la clé relue.
- **RP-3 et RP-4 tenues** : la TSA est revenue en 3 s, Chains en 4 s.
- **RP-5 tenue** : un jeton d'horodatage signé à 15:49:41Z, vérifié sur l'hôte par `openssl ts -verify`. Il est refusé contre un autre contenu et contre la CA TLS du PoC, et la chaîne servie est égale à la chaîne émise.
- **RP-6 tenue** : plus aucune charge non prête (Deployments, StatefulSets, DaemonSets).
- **Non vérifiés** : les passages planifiés suivants, Alloy (Events), Kata et Kyverno, tous hors de l'accord.

### Additif du 18/12 : les copies sous la voie 443 (à sec)

Écrit le 18/12 à partir de 16:17:27Z (`date -u`), après le « continue » du propriétaire de 16:13:38Z (journal de la session). Ce mot ne vaut que la préparation à sec. Les prédictions ci-dessus ne sont pas réécrites : cet additif reprend celles que la sonde H a rendues caduques, et précise T-0.

**Ordre suivi, changé** : les lignes 15 et 235 plaçaient les copies après l'accord de l'envoi 1. Elles sont écrites **avant** la question de l'envoi 1, avec l'étape `sec`. Raison : `sec` ne touche que l'hôte, hors réseau. Elle relève de l'accord du 18/11 pour les lancements locaux. La question du banc portera ainsi sur des copies déjà contrôlées. Ni `kubectl`, ni Zot, ni signature avant cette question. L'étape `banc` n'est pas écrite.

**Lectures faites pour cet additif** (locales) :
- **La porte lit le nom de la Task, pas celui de l'entrée de la pipeline** : `_forme` exige `tekton.task_ref(q).name == "prefetch-deb"` (`08-trust-plane/politique/porte/porte.rego`, lignes 185 à 188).
- **Les bundles entrent dans la pipeline par digest** (`d12-t2.sh`, lignes 211 à 213). La copie de `builder-sbuild` ne peut donc s'écrire qu'après la poussée des bundles des tâches : elle reste à l'envoi 2, comme prévu au tableau.
- **Caches** (lus à 16:13:44Z) : `16/u24-be1` (1,5 Go), `16/u24-be1b` (1,1 Go), `16/u24-i`, `16/u24-l1`, `16/u24-ca` et `16/u24-t` (sous-dossier `sonde443` seul) sont présents.
- **BE1b date du 14/12** (15:33:54Z à 15:34:39Z, 45 s), donc d'avant la mise à niveau de l'hôte du 15/12. La recette de BE1b n'a pas été rejouée depuis.
- **Témoins de la 08c** : le lot y est monté sous `/etc/ca-ubuntu` (`sortie-builds.sh`, `temoins_noble`). La copie reprend ce chemin.

**Noms** :
- le `metadata.name` de la Task reste **`prefetch-deb`**. La porte (`_forme`) et les deux politiques de sortie l'exigent ;
- l'entrée de la pipeline s'appelle **`prefetch-noble`**. La politique `prefetch-deb-noble-sortie` retient `tekton.dev/pipelineTask: prefetch-noble` ;
- la pipeline de P devra nommer son entrée `prefetch-noble` elle aussi. Sinon, son pod n'aura que le 80 et le prefetch tombera ;
- le pod nu `essai-u24-prefetch` du banc portera **les deux étiquettes**. `d12-t.sh` (ligne 320) n'en pose qu'une, `tekton.dev/task`.

**Copie de `prefetch-deb`** : T-2 s'écrit maintenant ainsi, en remplacement de « seuls l'image et le script changent ».
- **Image** : l'amorce `amont/library/ubuntu@sha256:b7521181…`, digest relu dans le journal de I.
- **Paramètres** : les mêmes noms, plus **`ca-sha256`**, le sha256 du lot fixé par la pipeline. C'est un choix de session : le lot suit l'instantané, comme les sha256 des `InRelease`, déjà fixés par la pipeline. La Task, une fois signée, n'en dépend pas.
- **`instantane-securite`** est gardé, pour que la pipeline de P garde la forme de bookworm. Il doit égaler `instantane` : Ubuntu sert les deux poches sous une seule base. Sinon, arrêt.
- **Résultats** : mêmes noms ; URI en `…/dists/noble/InRelease` et `…/dists/noble-security/InRelease`.
- **Volume** : le ConfigMap `ca-snapshot-ubuntu`, monté en lecture seule sous `/etc/ca-ubuntu`.
- **Script** :
  - garde `https://snapshot.ubuntu.com/ubuntu/[0-9]*T[0-9]*Z` ;
  - avant tout `apt-helper`, sha256 du lot monté égal à `ca-sha256`, sinon arrêt ;
  - une seule base dans `tele` ;
  - index `main` et `universe` (`binary-amd64/Packages.xz`) des deux poches, avec leurs copies by-hash, sans `Translation-en` ;
  - garde `pool/main/*.deb|pool/universe/*.deb`.
- **Options d'`apt-helper`** : celles de SO-1 à SO-3, à l'identique : `Debug::NoLocking=1`, `Acquire::https::CaInfo=/etc/ca-ubuntu/ca-certificates.crt`, `Acquire::https::AllowRedirect=false` et `Acquire::Retries=0`.
  - `AllowRedirect` et `Retries` restent **non éprouvées** : une option mal nommée serait ignorée sans message.
  - Avec `Retries=0`, un 5xx arrête la tâche. Le choix d'une reprise interne d'apt reste ouvert avant la signature.

**T-0 précisé** : deux bâtis au lieu d'un. Le second n'a de portée que si le premier tient, puisque l'hôte a changé depuis BE1b.

| N° | Bâti | Attendu |
|---|---|---|
| T-0a | **Contrôle** : la recette de `a1` de BE1b, à l'identique, sur le miroir de BE1 tel quel (lu, jamais écrit) | rc 0 et **`835c2f4a…`** |
| T-0b | **Forme neuve** : même recette sur un arbre neuf sous `16/u24-t/`, de la forme exacte qu'écrira la copie. On y trouve les deux `InRelease`, les quatre `Packages.xz` et leurs copies by-hash, et les 132 `.deb` du chroot, pris dans le miroir de BE1 et revérifiés contre `chroot-noble.txt`. Aucun `Packages` non compressé | rc 0 et **`835c2f4a…`** |

**Lecture écrite d'avance** :
- les deux tiennent : la forme `Packages.xz` seule est établie ;
- T-0a tient, T-0b non : **la forme est en cause**, arrêt avant le banc ;
- T-0a tombe : **l'hôte est en cause** (mise à niveau du 15/12). T-0b n'a alors pas de portée ; arrêt et question.

Chaque bâti écrit au plus 386 Mo de tar et une racine extraite, effacée à la fin (environ 1,2 Go au pic).

**T-4 complété** : le sha256 du lot (`b918b8b1…`) est lu dans le journal de `lot`, jamais recopié.

**T-6 repris** : il n'y a **aucune URL en `http://`** dans la copie de `prefetch-deb`. Le reste de T-6 est inchangé.

**T-8 repris** :
- `prefetch` télécharge en HTTPS, TLS vérifié par le lot monté, dont le sha256 est relu dans le pod avant toute requête ;
- il produit deux `InRelease` aux sha256 fixés, 4 `Packages.xz` et leurs 4 copies by-hash, et **205 paquets, 121 106 378 octets**, avec le code 0 ;
- il sort par `prefetch-deb-noble-sortie` (443), en service et non modifiée.

**Confiance : basse à moyenne**, pour trois raisons :
- les 49 chemins à `+`, `~` ou `%` ne sont pas éprouvés en HTTPS vers ce service ;
- des 5xx ont été vus au relevé, et `Retries=0` ;
- le passage de l'étiquette d'un TaskRun au pod n'est tenu qu'à B (ici, pod posé à la main).

**Portée de l'envoi 1, reprise** :
- au lieu de « sortie du pod `prefetch` en HTTP (port 80) » : environ 211 connexions HTTPS vers `snapshot.ubuntu.com` (6 index et 205 paquets, environ 140 Mo), par la politique noble en service, sans la modifier ;
- le pod monte le ConfigMap en service ;
- avant le banc, lecture (`kubectl get`) de `prefetch-deb-noble-sortie` et du ConfigMap, avec relecture du sha256 de sa clé ;
- reprises non comprises.

**Écrit dans ce tour** : les trois copies de tâches sous `ubuntu2404/taches/` et l'étape `sec` de `u24-t.sh`, puis la relecture, le commit et le lancement de `sec`. Viendra ensuite la question de l'envoi 1 : « Banc complet », « Pods courts » ou « Pas maintenant ».

### Résultat de l'étape `sec` (2026-12-18T16:32:30Z à 16:33:28Z) : 73 cas, 0 écart

Journal : [`u24-t-sec-passage1.log`](u24-t-sec-passage1.log). Copies et script commités en `3427fc1d`, relus par le conseiller sur ce commit, retouchés en `d5e0e0e2` (filtre `sc-` de T-6, `find` sans message au journal, effacements littéraux), lancés sur `d5e0e0e2`. Les retouches ne sont pas relues.

- **T-0a tenue** : la recette de BE1b, rejouée sur le miroir de BE1 après la mise à niveau de l'hôte, redonne **`835c2f4a…`**, soit 386 048 000 octets. L'hôte n'est pas en cause.
- **T-0b tenue** : la même recette sur l'arbre de la forme de la copie (`Packages.xz` seul, sans `Packages` ni `Translation`, 142 fichiers) redonne **`835c2f4a…`**. **La forme `Packages.xz` seule est établie pour le chroot.** La racine bâtie sur cet arbre reste à T-12, au banc.
- **T-1 tenue** : les trois sources signées sont acceptées par la clé des tâches. Repoussées dans un Zot jetable local (`TZ=Europe/Paris`), elles redonnent `c97c73d4…`, `fda4f065…` et `b4635986…`.
- **T-2 tenue** : les chemins JSON différents sont exactement ceux de l'additif pour les trois copies. Dans `construire-builder`, les six blocs nommés sont égaux à la source : `mm`, amorce, contrôle de Go, ajout de Go, témoins TCP et layout OCI.
- **T-3 tenue** : joués hors réseau avec un faux `mmdebstrap`, les arguments de `mm chroot` égalent ceux de BE1b, au chemin du miroir, à la cible et à la place de `--skip` près (position 4 contre 5). `mm racine` reçoit `--variant=minbase`, l'`--include` de L1 et 7 crochets. Les deux reçoivent `SOURCE_DATE_EPOCH=1796860800`.
- **T-4 tenue** :
  - l'union fait **205 chemins et 121 106 378 octets**, tous sous `pool/main` ou `pool/universe` ; l'amorce y est incluse ;
  - huit sommes ont été lues, une par source ;
  - le lot du cache égale le journal de `lot` ;
  - `bin/node`, extrait par la commande même de la copie, égale le témoin `8d6c23ef…`. Cette somme vient d'une note (`u24-node-forme-question.md`, ligne 11), pas d'un journal : c'est l'extraction qui la tient ici.
- **T-5 et T-6 tenues** : racines, tars, arbre et Zot jetable sont effacés, et rien n'est écrit hors de `16/u24-t/sec`. Les copies ne portent aucune trace de Debian, aucune URL en `http://`, aucune adresse ni aucun nom de VM neufs.
- Marqueur `16/u24-t/sec-ok` écrit (sha256 des trois copies).

**Choix de session non nommés dans l'additif**, tous dans `construire-builder` :
- le paramètre `node-bin-sha256` (témoin de `bin/node`, fixé par la pipeline) ;
- la garde `https://snapshot.ubuntu.com/ubuntu/…` sur `instantane` ;
- le retrait des paramètres `instantane-chroot`, `inrelease-chroot`, `instantane-securite` et `liste-chroot` (arbre unique).

**Constat hors de T** : la place libre de `/home` est de 136 Go, contre 225 Go au début de BE1b le 14/12. La baisse ne vient pas de `sec`, qui occupe 73 Ko. Sa cause n'est pas lue.

**Suite** : la question de l'envoi 1 (banc). L'étape `banc` s'écrit après l'accord.

### Envoi 1 : accord et script du banc

**Accord** : « Banc complet (Reco.) », question à 2026-12-18T16:34:21Z, réponse à 2026-12-18T16:36:20Z (journal de la session) ; reprises non comprises.

**Script** : [`u24-t-banc.sh`](../u24-t-banc.sh), un fichier à part sur le modèle de l'étape `banc` de `d12-t.sh`, au lieu d'une étape de `u24-t.sh`. Cet écart de forme est dit ici. Il n'écrit qu'après lecture du marqueur `sec-ok` : les sha256 des trois copies doivent être ceux qu'a jugés `sec`.

**Précisions ajoutées aux prédictions T-7 à T-20** :
- **avant le banc** :
  - la politique noble est relue ;
  - le sha256 de la clé du ConfigMap doit égaler celui du lot, sinon arrêt sans rien créer ;
- **T-8** : le pod affiche le sha256 du lot monté. L'arbre compte 215 fichiers : 205 `.deb`, 2 `InRelease`, 4 index et 4 copies by-hash, aucun index non compressé ;
- **T-12** : l'utilisateur `constructeur` a l'UID 1000 ;
- **T-14** : outre la somme, un relevé par entrée (`tar -tv --full-time`) est comparé à celui de `a1` de BE1b, hors Go et Node. Sans contenu, c'est une explication, pas une preuve ;
- **T-15** : `/usr` fusionné se lit par trois liens, `./bin`, `./lib` et `./sbin` vers `usr/` ;
- **T-20** : la durée est mesurée tirages compris, faute de les séparer ; le seuil de 20 min est gardé.

Hors cluster, avant le commit, les valeurs lues et les trois pods rendus sont éprouvés sans `kubectl` : 6 contrôles OK, deux étiquettes sur le pod de prefetch, montages en lecture seule. Le dossier de l'essai, dans le scratchpad, est effacé ensuite.

**Relecture** : faite par le conseiller sur `a29eefcd`. Retouches ensuite, non relues :
- `--utc` aux deux `tar -tv` (UTC dans le pod, heure de Paris sur l'hôte : un faux écart d'une heure par entrée) et `LC_ALL=C` dans le second `exec` (« link to » au lieu d'une traduction) ;
- dépouillement des relevés en fonction, gardé contre un relevé vide ;
- **attente du DNS propre au banc** : premier `initContainer` du pod de prefetch, `getent hosts snapshot.ubuntu.com`, 6 essais à 5 s, hors de la copie (`sec-ok` reste valable).
  - Mesure ajoutée : DNS résolu au premier essai.
  - **Lecture écrite d'avance** : s'il faut plus d'un essai, la Task n'a pas cette attente, et c'est à décider avant la signature.

**Dépouillement éprouvé hors cluster** sur `a1.tar` de BE1b, servi comme chroot et comme racine :
- T-15 tenue : 132 triplets, `sources.list` à deux lignes en `https`, 3 liens de `/usr` fusionné, 0 ligne `W:` ;
- T-14 tenue : 0 différence sur 10 304 entrées ;
- les deux écarts de T-12 sont attendus, puisque `a1` n'est pas la racine.

Dossier d'essai effacé après annonce.

**Chemins de l'union** : 0 avec `%`, 26 avec `+`, 28 avec `~`. Un échec de T-8 sur l'un d'eux se lira d'abord comme un encodage de l'URL, pas comme le service.

**Portée, à dire** :
- le second `exec` et les comptes Grafana (au plus 21 requêtes : 3 pods, 7 essais) sont dans la portée commitée (ligne 225), mais n'ont pas été rappelés dans le message de la question ;
- T-10 ne montre le refus d'écriture que pour `entrees` ; pour `go` et `node`, il n'est tenu que par l'absence d'arrêt ;
- la collecte des journaux de pods dans Loki n'a pas été relue depuis le redémarrage des VM : un écart sur T-18 ne met pas la construction en cause.

### Résultat du banc, passage 1 (18/12, 16:44:17Z à 17:11:57Z) : construction coupée, 12 écarts

[Journal](u24-t-banc-passage1.log), sur `f80052b8`. Le script rend le code 1.

**Tenu**
- Lectures de départ : copies égales au marqueur `sec-ok` ; politique noble relue (sélecteur à deux étiquettes, 443/TCP hors plages privées) ; clé du ConfigMap égale au lot `b918b8b1…`.
- **T-7** : admission à blanc des quatre objets.
- **T-8** (prefetch, 16:44:19Z à 16:46:34Z) :
  - DNS résolu au premier essai, donc l'attente propre au banc n'a pas servi ;
  - lot monté vérifié ; 205 paquets pour 121 106 378 octets ; 4 index ;
  - arbre de 215 fichiers (204 `.deb` sous `main`, 1 sous `universe`, aucun index non compressé) ;
  - les deux résultats d'instantané en `https`, avec les `InRelease` `cdb2f31d…` et `b5e9600a…`.
- **T-9** (preparer, 10 s) : archives Go et Node aux sommes fixées ; résultats `oci://` aux digests `2dfbca42…` et `dcfc491f…`.
- **T-10** : pod Kata prêt en 8 s ; 4 témoins réseau en échec ; écriture refusée sur `entrees` ; miroir, Go et Node revérifiés.
- **T-18** : des lignes dans Loki pour les trois pods. **T-19** : aucun TaskRun ; pods et PVC retirés à 17:11:57Z.

**Coupé** : la copie de `construire-builder` ne rend plus rien après la revérification de l'archive Node (16:46:55Z). Le délai de 1 500 s du banc l'arrête à 17:11:55Z (code 124).
- La commande en cours était **l'installation de l'amorce** (`apt-get install` hors ligne de 21 paquets). Sa sortie allait dans `/w/apt-amorce.log`, perdu avec le pod.
- T-11 à T-17 n'ont donc pas de résultat : ce sont 10 des 12 écarts. Les deux autres sont T-20 (1 659 s) et le code du script.

**Cause probable, non mesurée** : debconf attend une réponse pour `tzdata`.
- À L1 ([journal](u24-l1-local.log), 11/12), la même commande, sans `DEBIAN_FRONTEND`, retombait sur le frontal Teletype. L'entrée était `/dev/null`, et l'installation rendait 0 sans attente.
- Au banc, le script tournait par `kubectl exec` **sans `-i`**, dans un invité Kata. Son entrée n'était pas `/dev/null` en local : ce qu'elle était dans le pod n'est pas lu.
- `u24-l1.sh` l.301 prévoyait ce cas : « la variante de T portera DEBIAN_FRONTEND=noninteractive ». Ce n'était écrit que pour un code 124 à L1, qui n'est pas venu. **La copie ne porte pas cette variable : c'est l'oubli que ce passage révèle.**
- Ce que la Task ferait sous un vrai TaskRun (entrée de l'étape) n'est pas lu non plus.

Les reprises n'étaient pas comprises dans l'accord : la suite se demande.

### Cause mesurée en local (18/12, 17:15:38Z à 17:17:11Z)

[`u24-t-debconf.sh`](../u24-t-debconf.sh), commité avant le lancement (`2461a924`) ; [journal](u24-t-debconf.log). Hors réseau (`unshare -n`), deux racines neuves de la couche `245c91b0`, les 21 `.deb` de L1 revérifiés. L'entrée est un tube tenu ouvert.

- **A**, commande de la copie sans `DEBIAN_FRONTEND` : debconf retombe sur Teletype, affiche « Configuring tzdata » et la question de la zone géographique, puis attend. Code 124 au délai de 90 s ; `tzdata` reste « unpacked ».
- **B**, même entrée, `DEBIAN_FRONTEND=noninteractive` en préfixe : code 0 en 2 s, 21 paquets ; `/etc/timezone` vaut `Etc/UTC`.
- **Défaut du script, dit ici** : sa ligne « lecture » affiche « autre issue : A = , B = 0 ». Sous A, la ligne du code suit l'invite sans retour à la ligne, et l'analyse la manque. Les codes se lisent sur les lignes de l'essai : A = 124, B = 0.

Lecture faite d'avance : **mécanisme et remède mesurés**. Reste non mesuré : que l'entrée d'un `exec` sans `-i` sous Kata soit ouverte, et ce qu'est l'entrée d'une étape de TaskRun.

**Correction de la copie** : `DEBIAN_FRONTEND=noninteractive` en préfixe de la seule commande `apt-get install` de l'amorce, avec trois lignes de commentaire au-dessus du bloc.
- `mmdebstrap` et ses crochets gardent leur environnement, donc la condition du témoin `835c2f4a` ne bouge pas.
- L'amorce n'entre pas dans les sorties. Son fuseau (`Etc/UTC`) ne touche que la racine du constructeur, pas le chroot.
- T-2 de `sec` admet cette différence d'une ligne dans le bloc « installation de l'amorce », et elle seule.
- `sec` est à rejouer : le sha256 de la copie change. Le passage 1 est renommé [`u24-t-sec-passage1.log`](u24-t-sec-passage1.log), le marqueur `sec-ok-passage1` ; le dossier `16/u24-t/sec` a été effacé après annonce.

**Prédiction du passage 2 de `sec`** : 73 cas, 0 écart, comme au passage 1. Le bloc de l'amorce de T-2 se lit « égal (… lignes) hors DEBIAN_FRONTEND (1 ligne) ». T-0a et T-0b redonnent `835c2f4a…`.

**Résultat du passage 2 de `sec`** (18/12, 17:18:21Z à 17:18:54Z, [journal](u24-t-sec.log)) : 73 cas, 0 écart, marqueur `sec-ok` écrit. Le bloc de l'amorce se lit « égal (6 lignes) hors DEBIAN_FRONTEND (1 ligne) », les cinq autres blocs sont égaux, et T-0a et T-0b redonnent `835c2f4a…`.

### Passage 2 du banc : retouches et prédictions (à sec, avant la question)

**Retouches de `u24-t-banc.sh`** :
- le journal du passage 1 est renommé [`u24-t-banc-passage1.log`](u24-t-banc-passage1.log), et le cache `16/u24-t/banc` est renommé `banc-passage1` (rien d'effacé) ;
- **entrée relevée** : avant le script, `readlink /proc/self/fd/0` par un `exec` de même forme (sans `-i`) ;
- **diagnostic si la construction échoue**, par un `exec` fait avant tout retrait :
  - les processus, avec leur état et leur entrée ;
  - la fin de `/w/apt-amorce.log` et de `/w/mm-*.log` ;
  - le contenu de `/w` ;
- l'accord attendu n'admet plus que la réponse à la question de reprise : « Banc complet (Reco.) » ne comprenait pas les reprises ;
- le relevé d'entrée lit aussi `/proc/1/fd/0`, l'entrée du processus principal du conteneur : c'est le plus proche d'une étape de TaskRun, utile à l'envoi 2.

Le script de construction tourne toujours par `exec` sans `-i`. C'est voulu : la correction de la copie est éprouvée dans la condition qui l'a figée.

**Prédictions** : T-7 à T-20 inchangées. On ajoute :
- **entrée d'un `exec` sans `-i`** : pas `/dev/null`. Confiance moyenne : la coupure du passage 1 et la mesure A l'expliquent, mais l'entrée n'est pas lue ;
- **T-11** : installation de l'amorce en moins de 60 s (2 s en local) ;
- **lecture de l'autre branche** : si l'entrée est `/dev/null` et que T-11 tient, la coupure du passage 1 reste inexpliquée. Le remède aurait alors agi par une autre voie, à dire avant l'envoi 2 ;
- **T-20** : la durée se lit cette fois ; le seuil de 20 min est gardé. Au passage 1, prefetch et preparer prenaient environ 2 min 30 s.

**Essai C** (18/12, 17:23:42Z à 17:23:55Z ; [`u24-t-entree.sh`](../u24-t-entree.sh), commité avant le lancement en `89011b29` ; [journal](u24-t-entree.log)) : le segment réel de la copie, joué hors réseau, entrée sur un tube tenu ouvert.
- Amorce par la commande préfixée : code 0 en 2 s.
- `mm chroot buildd` avec le vrai `mmdebstrap` 1.4.3 : code 0 en 9 s ; une ligne « skipping » ; `./dev` vide ; chroot égal à `835c2f4a…` (386 048 000 octets).
- **Un KO, qui vient du motif** : `readlink` rend le chemin du fifo (`/tmp/entree-1`), non `pipe:[…]`. C'est bien le tube nommé tenu ouvert de l'essai A.
- **Non joué** : `mm racine`, faute des 73 `.deb` propres à la racine dans le cache local (il faudrait un téléchargement). La racine `minbase` n'a donc jamais été bâtie pour de vrai : au passage 1, la coupure est venue avant elle. En revanche, `mmdebstrap` 1.4.3 pose lui-même `DEBIAN_FRONTEND=noninteractive` et `DEBCONF_NONINTERACTIVE_SEEN=true` (l.4478 du script du paquet, lu dans le `.deb` du cache).
- Restent non mesurées : les deux entrées sous Kata, celle d'un `exec` sans `-i` et celle d'une étape de TaskRun.

**Portée de la reprise** : le banc complet. Le PVC est retiré, donc la construction seule n'a plus de miroir.
- Environ 211 connexions HTTPS vers `snapshot.ubuntu.com`, environ 140 Mo, une seconde fois.
- Le PVC de 3 Gi, trois pods nus.
- Les `exec` : copie du script, entrée, script, relevés, et diagnostic en cas d'échec.
- Les comptes Grafana : au plus 21 requêtes.
- Tout est retiré à la fin, même en cas d'échec.
- Les reprises ne sont comprises que si la réponse les nomme. **Borne** de « Relance, reprises incl. » : au plus deux passages de plus, avec le même script au même commit, et pour une cause externe seulement (5xx, DNS). Toute correction de la copie ou du banc se redemande.

### Résultat du banc, passage 2 (24/12, lancé à 09:54:20Z) : tué par manque de mémoire de l'hôte, aucune mesure

**Accord** : « Relance (Reco.) », question à 2026-12-18T17:24:35Z, réponse à 2026-12-24T09:52:34Z (journal de la session) ; reprises non comprises. Script de `28aac721`, inchangé.

**Aucune prédiction n'est jugée.** Le [journal](u24-t-banc-passage2.log) est vide : `sed` gardait sa sortie en tampon, perdue avec le processus. Le cache (renommé `banc-passage2`) montre le rendu et l'admission à blanc jusqu'à 09:54:22Z, et aucun relevé du pod de prefetch, qui n'est donc pas allé au bout de sa lecture.

**Ce qui s'est passé** (journal du noyau de l'hôte) :
- 09:54:20Z : lancement avec **4 206 Mo disponibles**, sans échange. À 09:52:59Z, 81 s plus tôt, 7 385 Mo.
- 09:58:16Z : une garde ajoutée par la session relève 1 929 Mo et demande le retrait du pod de construction, qui n'existait sans doute pas encore. Elle ne pouvait pas rendre de mémoire à l'hôte.
- 09:58:31Z et 10:01:44Z : le noyau tue l'application Claude, donc le banc, avant son retrait. L'heure exacte de la mort du banc n'est pas relevée.
- 10:01:49Z : le noyau tue la VM `sc-confiance` (plan de contrôle, etcd), arrêt brutal. `sc-stockage` et `sc-build` s'arrêtent à 10:02:34Z et 10:02:35Z, cause non établie.

**Occupation à la première coupure** : 23,7 Go de mémoire partagée (surtout `/tmp`, en mémoire), 19,0 Go pour les trois VM, 6,7 Go pour deux `rustc`. `sc-build` n'a pas dépassé 3,3 Go : le banc n'a pas fait grossir la VM, mais il a été lancé sans marge.

**Erreurs de la session** : lancement sans seuil de mémoire ; garde ajoutée hors de la portée annoncée, non commitée et inefficace ; banc rattaché à l'application, donc tué avec elle.

**Relu le 25/12** (10:17:23Z à 10:18:16Z, cluster rallumé par l'autre session ; `kubectl` en lecture, comptes de Loki par Grafana, sans contenu) :
- Le pod `essai-u24-prefetch` n'existe plus. Dans l'audit, `system:admin` le supprime à 09:58Z et le kubelet achève à 09:59Z : **le retrait du banc avait commencé**, et le script est mort avant le volume.
- Le pod a été affecté à un nœud. Son état est écrit 4 fois à 09:54Z, puis plus jusqu'à la suppression. Il n'avait donc pas fini en 4 minutes, contre 2 min 15 s au passage 1. Ce comportement est compatible avec un téléchargement ralenti par l'hôte, mais **la cause n'est pas établie** : aucune de ses lignes n'est dans Loki, alors que `sc-build` envoyait 3 669 lignes dans la même fenêtre.
- Le PVC `essai-u24-t`, seul objet resté, est retiré à 10:18:16Z.
- Après l'arrêt brutal de `sc-confiance` : trois nœuds `Ready`, `etcd` et `readyz` conformes. OpenBao n'est pas descellé ; Chains et la TSA sont arrêtés, comme avant le banc. L'intégrité de Zot n'est pas relue.
- `sc-stockage` et `sc-build` ont été éteintes par le propriétaire, selon l'autre session.

**Lecture pour le passage 3** : si le prefetch dépasse de nouveau 4 minutes avec une mémoire suffisante, la cause est dans le cluster ou chez le service distant.

### Passage 3 : retouches (à sec, avant la question)

- **Pod absent** : l'attente s'arrête si la garde a retiré le pod.
- **Mémoire** : le seuil de départ est calculé au lancement. C'est la somme de ce que les VM peuvent encore prendre (alloué moins occupé), de 5 500 Mo pour les autres charges (pris en 5 min 17 s le 24/12) et de 3 000 Mo de marge. En dessous, rien n'est créé. Le script ne maîtrise pas les autres sessions (compilations, `/tmp` en mémoire). Pendant le banc, une garde retire les pods du banc sous 3 000 Mo ; elle arrête la hausse, sans rendre la mémoire déjà prise. Le minimum est écrit au journal.
- **Journal** écrit ligne à ligne (`sed -u`).
- **Lancement par `systemd-run --user`**, hors de l'application. L'arrêt de l'unité joue le retrait : éprouvé en local sur un script témoin, directement et sous `mise exec`. L'essai a montré deux défauts, corrigés : le shell principal mourait avant le retrait, et `kill` d'une garde déjà morte arrêtait le `trap` sous `set -e`.
- Un arrêt par SIGKILL ou une coupure de l'hôte laisserait encore les objets en place.

Prédictions T-7 à T-20, entrée et portée du passage 2 inchangées. S'y ajoutent les retraits de pods par la garde, si elle se déclenche.

### Résultat du banc, passage 3 (25/12, retrait à 10:33:28Z) : tenu, 1 écart de motif

**Accord** : « Relance gardée » (réponse tapée ; le journal du banc porte le libellé du bouton, « Relance gardée (Reco.) »), question à 2026-12-25T10:18:37Z, réponse à 2026-12-25T10:22:45Z (journal de la session) ; reprises non comprises. [Journal](u24-t-banc.log), script de `90ab4aff`, 362 s. Mémoire de l'hôte : 20 726 Mo au départ pour un seuil de 17 876, 14 403 Mo au minimum ; la garde n'a pas servi.

| # | Résultat |
|---|---|
| T-7 à T-10 | tenues ; prefetch en 113 s, DNS au premier essai, preparer en 8 s |
| Entrée d'un `exec` sans `-i` | `pipe:[…]`, comme prédit : **un tube, pas `/dev/null`**. Celle du processus 1 est aussi un tube |
| T-11 | tenue : amorce installée en 30 s (2 s en local), code 0 |
| T-12 | tenue : racine bâtie **pour la première fois**, 171 paquets, 0 différence ; `constructeur` à l'UID 1000 |
| T-13 | tenue sur le fond ; **1 écart de motif**, lu plus bas |
| T-14 | tenue : chroot `835c2f4a…`, 386 048 000 octets, 0 différence par entrée avec `a1` |
| T-15 | tenue : 132 paquets, `sources.list` en `https`, `/usr` fusionné |
| T-16 | Go et `bin/node` ajoutés ; relevés ci-dessous |
| T-17 | tenue, mais pas par le pic affiché, lu plus bas |
| T-18 à T-20 | tenues : trois pods dans Loki, aucun TaskRun, tout retiré, 362 s |

**Relevés de T-16** (une seule construction, sans second passage pour les comparer) :
- couche racine `bb953d7e…`, 224 519 680 octets ;
- chroot avec Go `978a326a…`, puis avec Go et Node `3ec94193…` (784 138 240 octets) ;
- couche du chroot `5fb368fa…`, 784 148 480 octets ;
- manifeste `4f4bc2bc5aad22a67f79d7b5eea7b5efe7f10fdd395c6aeb3bd03dcc80f72c39`.

**L'écart de T-13** est un faux positif : le motif compte le texte du crochet, que `mmdebstrap` recopie (« I: running --customize-hook… »). Aucune ligne ne commence par `W:`. Le banc bookworm avait le même écart ; le motif avait été repris sans être corrigé.

**Le pic du tmpfs est faux** : « 406 Mo sur 87 relevés », alors que les étapes montent à 1 710 Mo. L'échantillonneur s'est arrêté en route : `/w` tient au moins 583 Mo après le chroot, et aucun relevé ne dépasse 406 Mo. Cause probable, reproduite en local seulement : `du` échoue une fois (fichier disparu pendant la mesure), et `set -euo pipefail` arrête la boucle. C'est une explication probable des 395 Mo de bookworm, notés « non expliqué » au jalon B. T-17 se juge donc sur le plus haut relevé par étape, 1 710 Mo, et sur le code 0 ; **le maximum entre deux étapes n'est pas mesuré**. `memory.peak` (2 396 438 528 octets) n'est pas retenu : rien ne montre qu'il compte le tmpfs sous Kata. Seul le message est faux, aucune sortie n'en dépend. La copie n'est pas modifiée ici, pour rester celle que le banc a jugée.

**Ce que le passage 3 établit** : une entrée ouverte explique la coupure du passage 1, et le remède tient en place. L'entrée d'une étape de TaskRun n'est pas lue. Sur le téléchargement resté inachevé au passage 2 : 113 s ici, avec assez de mémoire ; cela appuie un ralentissement par l'hôte, sans le prouver.

**Reste pour T** : l'envoi 2 (pipeline, signature, bundles `16-u24`), avec ses prédictions avant la question.

## Budget

À 16:08:19Z le 14/12, la borne calendaire de la 16 vaut **234,1 h**, depuis 2026-12-04T22:00:45Z, pour 160 h estimées. Le seuil des 2× (320 h) tombera vers le **2026-12-18 à 06:00Z**. Restent T (ce document, plus gros que celui de bookworm), B, L2, P, D (avec BE2), Q, S et RV. **La décision des 2× arrivera avant la fin de la cible Ubuntu.**

## Limites

- Le banc joue les scripts hors de Tekton : les paramètres neufs, le second résultat de `preparer-builder` et le workspace `node` ne sont substitués par Tekton qu'à B. Cette limite est à couvrir par les prédictions de l'envoi 2, comme pour bookworm.
- La porte ne distingue pas la suite (limite du dessin).
- Le chemin de 1.5.7 avec `mknod`, celui de la VM, reste à RV.
- Le PATH de sbuild 0.85.7 n'est pas lu (emplacement de Node).
- `-updates` reste hors des miroirs (« noble + security (Reco.) »).

**Additif du 18/12** (09:41:09Z, `date -u`) : le seuil des 2× est **franchi** depuis le 2026-12-18 à 06:00:45Z ; borne calendaire de 323,7 h, dont 89,1 h sans commit après le 14/12 à 16:32:39Z. La [décision des 2×](deux-fois-question.md) passe avant toute suite de T. (Additif rattaché à la section Budget.)

## Relectures

- Orientation relue par le conseiller avant l'écriture.
- Texte relu par le conseiller **après** le commit `40379f33`. Il a bloqué la question sur deux lectures (origine du `Packages` non compressé, `passwd` dans le chroot) et deux retouches de la sonde (chemin sans `+`, arrêts et reprises).
- Retouches faites ensuite, **non relues** : forme `Packages.xz` seul et T-0, fragilité du service, `passwd` lu dans sbuild 0.85.7, chemin de H2, arrêts de la sonde, volumes recalculés.
- **Choix de session, à confirmer par le propriétaire avant l'écriture des copies** : `/usr/local/bin/node`, la variante de `preparer-builder` pour Go et Node, le prefetch unique, `Packages.xz` seul et le PVC du banc à 3 Gi.
