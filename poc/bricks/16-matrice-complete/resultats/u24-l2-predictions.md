# Brique 16, Ubuntu 24.04 : L2, verrou noble, prédictions

Écrit le 25/12/2026, à sec, après « Continue » du propriétaire. Modèle : [`d12-l2-predictions.md`](d12-l2-predictions.md).

- **Lectures faites** : le dépôt, les caches locaux de noble et le code de sbuild 0.85.7 (`16/u24-sb085`). Aucune requête, aucune VM, aucun `kubectl`, aucune lecture du vrai Zot.
- **Accord** : L2 se joue **entièrement sur l'hôte, sans réseau**. L'accord du 18/11 la couvre (« Ne me demande plus oui ou non […] »). Le [dessin](u24-dessin.md) la disait « nommée » parce que L2 de Debian 12 tirait le chroot du vrai Zot. Ici, rien n'est tiré.
- **Relecture** : le conseiller a relu l'approche avant l'écriture, puis ce texte (`a95f0619`) et le script (`52d443c2`), avant le lancement. Retouches faites ensuite, **non relues** : écriture du verrou avant LU-13, contrôle de la version de sbuild, ligne d'`AptResolver.pm`, constat sur sbuild 0.89.3.

## Ce que L2 doit produire

Le **verrou** noble : la liste des paquets que `construire-deb` passera à sbuild (nom, version, architecture, sha256, taille, chemin). C'est l'entrée de P.

## Ce qui change depuis Debian 12

### Une seule étape, et `dumb-init` en plus

sbuild 0.85.7 (racine noble) ne fait pas comme 0.89.3 :

| Fichier (`Sbuild/`) | Lignes | Lu |
|---|---|---|
| `Conf.pm` | 964 à 968 | `CORE_DEPENDS` vaut `build-essential:native`, **`fakeroot:native`** |
| `Build.pm` | 828 à 831 | en mode `unshare`, sbuild y ajoute **`dumb-init`**, sans condition |
| `Build.pm` | 847 à 868 | `Build-Depends`, puis ces trois noms, dans **un seul** `install_deps('main', 'MAIN')` |
| `ResolverBase.pm` | 1157 à 1174 | en build natif, le qualificatif `:native` est retiré |
| `AptResolver.pm`, `ResolverBase.pm` | 79 ; 851 à 864 | `apt-get --purge … -o APT::Install-Recommends=false -q -yf install <factice>` |
| `Build.pm`, `ChrootUnshare.pm` | 2600 ; 287, 288, 330 | la compilation tourne **sous `/usr/bin/dumb-init`**, PID 1 de son espace |

- Il n'y a donc **pas d'étape fakeroot** séparée : `fakeroot` n'apparaît que dans `Conf.pm`.
- Le fichier `etc/sbuild/sbuild.conf` du paquet ne change rien (une seule ligne utile, `1;`). Aucun `sbuildrc` ni `core_depends` dans les briques 06, 07d, 10 et 16 (`git grep`).
- Chaîne passée à apt : `debhelper-compat (= 13), build-essential, fakeroot, dumb-init`.

### `dumb-init` n'a pas de verdict

- Il n'existe que dans `noble/universe` : 1.2.5-3, amont `Yelp/dumb-init`. Le [verdict de noble](verdict-u24.md) ne couvre pas `universe`.
- Il n'est cité nulle part dans le dépôt avant ce texte, et le doc 04 ne le connaît pas.
- Il est le **processus parent de toute la compilation** du deb : c'est le chemin critique.
- Sa santé n'est **pas lue** (date de la dernière release amont, entre autres).
- Le changelog de sbuild 0.85.7 l'introduit (« Unshare: use dumb-init for build »). sbuild 0.89.3, celui des chaînes trixie et bookworm, ne le cite plus (0 fichier de `Sbuild/` ni `usr/bin/sbuild`, copie du chroot lintian de la 06).
- **Prix d'un verdict « Risqué »** : changer de sbuild rouvrirait la racine noble, donc T et B.

**Conséquence** : le verrou de L2 reste **« candidat »** tant que `dumb-init` n'a pas de verdict au doc 04. P ne commence pas avant. Il faut un relevé (réseau, hôtes nommés), puis une question de verdict.

### Node amont

`nodejs` sort des `Build-Depends` ([cadrage de Node](u24-node-cadrage.md)). Le `control` de noble est écrit ici : [`ubuntu2404/packaging/debian/control`](../ubuntu2404/packaging/debian/control), égal à celui de Debian 12 hors `, nodejs`. Le reste du packaging (`rules`, `changelog`) relève de P.

### Un seul arbre

`main` et `universe` de `noble` et de `noble-security`, dans un seul arbre `pool/`. Mesuré dans les index du cache : 83 685 clés (nom, version, architecture), aucune présente dans les deux poches, aucun champ `Phased-Update-Percentage`.

## Entrées

| Entrée | Contrôle |
|---|---|
| Chroot : `16/u24-be1b/tars/a1.tar` (BE1b) | sha256 égal au « chroot sans Go amont » du journal de B (`835c2f4a…`, lu dans le fichier) |
| Index : `16/u24/noble` et `16/u24/noble-security` | `InRelease` égaux à ceux du journal de B ; `Packages.xz` égaux à leur `InRelease` |
| Liste du chroot : `ubuntu2404/chroot-noble.txt` | 132 lignes |

**Déduit, pas mesuré** : le chroot publié contient en plus Go et Node, ajoutés hors dpkg. Son `dpkg/status` devrait être celui de `835c2f4a…`. C'est jugé à D.

`16/u24`, `16/u24-be1b` et `16/u24-sb085` sont des entrées : gardés jusqu'à la fin de P.

## Témoin

Le témoin trixie de Debian 12 **ne peut pas être rejoué** : la graine n'est plus en cache. La méthode s'appuie sur ce qui est déjà mesuré :
- L2 de Debian 12 a rendu, sur trixie, les 158 paquets du `.buildinfo` réel ;
- le build réel de bookworm a déclaré les 165 paquets prédits (D-10), avec `fakeroot` et `libfakeroot` installés (D-12).

L'outil est le même, sans retouche ([`d12-l2-outils.py`](../d12-l2-outils.py)). Le `dpkg-genbuildinfo` de noble (1.22.6) est entre les deux versions déjà jugées (1.21.23 et 1.22.22). **Ce qui est propre à 0.85.7 est prédit ici et jugé à D.**

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| LU-1 | Sans réseau : `curl` vers `snapshot.ubuntu.com` échoue ; interface de l'espace : `lo` seule | haute |
| LU-2 | Chroot, `InRelease` et `Packages.xz` égaux aux valeurs du journal de B et des `InRelease` | haute |
| LU-3 | 132 paquets installés, égaux à `chroot-noble.txt` ; apt 2.8.4ubuntu0.1 ; dpkg-dev 1.22.6ubuntu6.6 ; `--admindir` accepté ; `sources.list` à deux lignes, `noble` puis `noble-security`, `main universe` | haute |
| LU-4 | Étape unique, forme ouverte : 0 `Remv` ou mise à niveau ; 0 ligne `NO_PUBKEY` ou « not signed » | haute |
| LU-5 | 0 paquet `nodejs` ou `libnode*` | haute |
| LU-6 | Nombre de lignes `Inst` entre 28 et 42 (41 pour bookworm, moins Node et ses dépendances, plus `debugedit` et l'étape de base) | moyenne |
| LU-7 | F, ce qui est installé hors de la clôture : {`dumb-init 1.2.5-3`, `fakeroot 1.33-1`, `libfakeroot 1.33-1`} | moyenne |
| LU-8 | Verrou sans aucun de `apt`, `libapt-pkg6.0t64`, `gpgv`, `ubuntu-keyring`, `golang-*`, `nodejs`, `libnode*`. Le motif reconnaît 4 noms dans `chroot-noble.txt` (il n'est donc pas vide) | haute |
| LU-9 | Lignes du verrou déjà dans le chroot : égales à l'octet à `chroot-noble.txt` | haute |
| LU-10 | Un seul paquet du verrou vient de `universe` : `dumb-init` | moyenne |
| LU-11 | Taille du verrou entre 145 et 170 lignes (extrapolation) | basse |
| LU-12 | Boucle fermée (apt ne voit que le verrou) : mêmes lignes `Inst`, même clôture, verrou = clôture ∪ F | haute |
| LU-13 | Mesure de contrôle, non bloquante : jouée après l'écriture du verrou, en étapes séparées (`build-essential` ; `debhelper-compat (= 13)` ; `fakeroot, dumb-init`), la résolution donne les mêmes paquets | moyenne |

### Issues écrites d'avance

| Issue | Lecture |
|---|---|
| LU-1 à LU-4 en échec | arrêt, rien n'est écrit dans `ubuntu2404/` |
| LU-7 : apt choisit `pseudo` (`universe`, `Provides: fakeroot`) | le verrou est écrit « candidat » ; le choix entre `pseudo` et `fakeroot` devient une question, avant P |
| LU-5 en échec | un paquet tire encore Node (« Risqué ») : verrou non écrit, question |
| LU-12 en échec | verrou non écrit |
| LU-13 en écart | la lecture de l'étape unique porte seule le verrou ; c'est dit, et jugé à D |

La boucle fermée est circulaire : elle dit que le verrou se suffit, pas que sbuild choisira ces paquets.

## Lieu, script et temps

Hôte seul, sans sudo ni pod (`unshare`). Dossier : `~/.cache/supply-chain-poc/16/u24-l2`, effacé à la fin. Place : environ 1 Go sur `/home`. Les VM sont allumées par une autre session : la mémoire disponible est relue avant l'extraction, avec un seuil de 4 000 Mo.

Script `u24-l2.sh`, écrit d'après `d12-l2.sh` après le commit de ce texte, puis commité, relu et lancé. Durée : une minute environ (34 et 37 s pour Debian 12, témoin et tirage compris).

## Résultat (25/12/2026) : L2 tenue, 0 écart, verrou candidat

Passage unique, de 19:46:41Z à 19:47:08Z, sur `a25b54f8` ([journal](u24-l2.log)) : **35 OK, 0 KO, 0 écart**. Le dossier de travail est effacé.

| N° | Issue | Mesure |
|---|---|---|
| LU-1 | **tenue** | `curl` sans réseau : code 6 ; interface : `lo` seule |
| LU-2, LU-3 | **tenues** | index et chroot égaux au journal de B ; 132 paquets ; apt 2.8.4ubuntu0.1, dpkg-dev 1.22.6ubuntu6.6 |
| LU-4 | **tenue** | 0 retrait, 0 mise à niveau ; 0 alerte de signature |
| LU-5 | **tenue** | ni `nodejs` ni `libnode*` |
| LU-6 | **tenue** | 35 lignes `Inst` |
| LU-7 | **tenue** | F = {`dumb-init 1.2.5-3`, `fakeroot 1.33-1`, `libfakeroot 1.33-1`} ; `pseudo` n'est pas choisi |
| LU-8, LU-9 | **tenues** | 0 paquet exclu ; 118 lignes déjà dans le chroot, égales à l'octet |
| LU-10 | **tenue** | un seul paquet de `universe` : `dumb-init` |
| LU-11 | **tenue** | 153 lignes : clôture de 150, plus F de 3 ; 119 199 266 octets |
| LU-12 | **tenue** | boucle fermée : mêmes 35 installés, même clôture |
| LU-13 | **tenue** | en étapes séparées : 0, 32 et 3 installés, les mêmes 35 paquets |

**Verrou candidat** : [`ubuntu2404/verrou-deb-sbuild085.txt`](../ubuntu2404/verrou-deb-sbuild085.txt) (nommé `verrou-deb.txt` jusqu'au passage à sbuild 0.89.3), 153 lignes, sha256 `f725480a…`.

### Lecture

- **Côté deb, `universe` ne sert plus qu'à `dumb-init`**, Node étant sorti. Un sbuild qui ne le demande pas rendrait la fermeture entièrement `main` (déduit de LU-7 et LU-10, pas rejoué).
- **À juger à D** : que sbuild 0.85.7 installe ces 35 paquets en une étape, et que le `.buildinfo` déclare les 150 de la clôture.
- **Ce que L2 ne dit pas** : rien sur la santé de `dumb-init`, ni sur le chroot publié (l'égalité de son `dpkg/status` est déduite).

### Suite

Le [relevé de santé de `dumb-init`](u24-dumb-init-predictions.md) est préparé à sec et demande un accord nommé (deux hôtes). Viennent ensuite le verdict au doc 04, puis P.

### Écarts et relecture

- **Substitut** : `dpkg-genbuildinfo` a lu le `changelog` de bookworm et un `debian/files` factice en `1.0.0-4`, faute de packaging noble complet (P). Que cela n'ait aucun effet sur la clôture est déduit.
- **Lancement** : le dessin disait L2 « nommée ». Elle est partie sans question, au titre de l'accord du 18/11, parce que rien n'est sorti de l'hôte.
- Les retouches de `a25b54f8` n'étaient pas relues au lancement.
- Le résultat a été relu par le conseiller sur `6582ff3e` ; cette section n'est pas relue.
