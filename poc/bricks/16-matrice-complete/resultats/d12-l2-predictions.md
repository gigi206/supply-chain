# Brique 16, Debian 12 : L2, verrou bookworm, prédictions

Écrit le 07/12/2026, à sec, après « continue » du propriétaire. Ce mot ne vaut que la préparation.

- **Lectures faites** : le dépôt, et les couches **locales** de la graine `sbuild-debian13@627a3614` (racine `999a0ae4`), lues par `tar -xOf`.
- **Rien d'autre** : aucune requête, aucun pod, aucune lecture du vrai Zot, aucune VM, aucune signature.
- **Relecture** : le conseiller a relu l'approche avant l'écriture. Ses points sont repris ci-dessous.
- **Rien n'est lancé.** Le script s'écrit après l'accord. Il est ensuite commité, relu par le conseiller, puis lancé.

## Ce que L2 doit produire

Le jalon L2 du [dessin](d12-dessin.md) (ligne 108) : le **verrou** bookworm, c'est-à-dire la liste des paquets que `construire-deb` passera à sbuild par `--extra-package`. Format : celui de [`07d/packaging/verrou-deb.txt`](../../07d-deb-go126/packaging/verrou-deb.txt), soit nom, version, architecture, sha256, taille et chemin, une ligne par paquet.

Le verrou se bâtit en deux temps. Sur trixie, la vérité est connue ; elle sert de témoin.

1. **(i) Ce qu'apt installe** : les lignes `Inst` de l'apt 2.6.2 du chroot bookworm, posé sur son propre `dpkg/status`, hors ligne, sur l'index gardé sous `16/d12`. L'appel rejoue celui de sbuild (section suivante), pas `apt-get build-dep`.
2. **(ii) Ce que le `.buildinfo` déclarera** : la clôture `Installed-Build-Depends` de `dpkg-genbuildinfo`, calculée sur le chroot plus les paquets de (i). C'est le critère que D jugera.

## Lectures faites (07/12, sans réseau)

### Le build réel ne voit que la fermeture

`07d-deb-go126/deb/construire-deb.signee.yaml` :
- ligne 70 : `--extra-package=/w/fermeture` ;
- ligne 71 : `sources.list` vidé dans le chroot.

Au jalon D, apt ne choisira donc que parmi le chroot et la fermeture. **Le verrou fixe seul le choix**. Le risque des « deux résolveurs » du dessin devient un risque sur le verrou lui-même :
- un manque fait échouer sbuild, fermé ;
- un paquet en trop ne serait relevé qu'à la comparaison avec le `.buildinfo`.

### L'appel de sbuild (couche `999a0ae4`, sbuild de la graine)

| Fichier | Lignes | Lu |
|---|---|---|
| `Sbuild/ResolverBase.pm` | 171, 1022 | `APT::Install-Recommends` à `false` |
| `Sbuild/ResolverBase.pm` | 1431 | le paquet factice dépend des `Build-Depends` fusionnés |
| `Sbuild/AptResolver.pm` | 82 | `apt-get -yf install <factice>:<arch>` |
| `Sbuild/Conf.pm` | 1246 | `CORE_DEPENDS` vaut par défaut `build-essential:native` |
| `Sbuild/Build.pm` | 1008, 1009 | la version de dpkg est lue **dans le chroot** (`dump_build_environment`) |
| `Sbuild/Build.pm` | 2544 à 2564 | `fakeroot:native` est installé si cette version est **antérieure à 1.22.12** |

### Constat nouveau : fakeroot

- Le dpkg du chroot bookworm est en **1.21.23** (`debian12/chroot-bookworm.txt`), donc antérieur à 1.22.12. sbuild y installera `fakeroot:native` dans une étape à part.
- `fakeroot` n'est ni dans le chroot bookworm (0 ligne), ni dans le verrou trixie (0 ligne). Le dpkg de trixie passe le seuil, et `Rules-Requires-Root: no` y évite fakeroot.
- Index bookworm en cache : `fakeroot 1.31-1.2` dépend de `libfakeroot` et de `libc6`.
- `debhelper 13.11.4` ne dépend pas de fakeroot (champ `Depends` lu dans l'index). fakeroot ne devrait donc pas figurer dans les `Installed-Build-Depends`.

**Conséquence** : sur bookworm, le critère du dessin (ligne 93, « verrou égal aux `Installed-Build-Depends` ») ne peut pas tenir tel quel. Le critère proposé pour D devient :

> verrou = `Installed-Build-Depends` ∪ F

F est l'ensemble des paquets installés par l'étape fakeroot et absents de la clôture. Prédiction : F = {`fakeroot`, `libfakeroot`}. Le dessin recevra un additif à la consignation.

### Le témoin trixie

- **Vérité** : `~/.cache/supply-chain-poc/07d/deb-go-4/lintian/sortie/sample-app_1.0.0-4_amd64.buildinfo`. Ses `Installed-Build-Depends` valent les 158 lignes du verrou, avec 0 différence (`construction-go-4.sh`, ligne 393).
- **Instantané du verrou trixie** : `20261105T000000Z` (`fermeture-go.sh`, ligne 37), le même que le chroot de la graine. Son index **n'est pas en cache**. Seuls ceux du 21/11 et du 26/11 le sont : 145 lignes sur 162 y sont identiques au 26/11 (`index-instantane.log`).
- **Couches locales** : celles de la graine (`999a0ae4` et la couche du chroot trixie `afb00709…`, 696 924 160 octets) sont dans la disposition OCI locale. Aucun tirage n'est nécessaire pour le témoin.

Deux formes de témoin :

| Forme | Ce qu'elle juge | Prix |
|---|---|---|
| **Complet** | (i) et (ii) sur trixie, avec l'index du 05/11 : la simulation doit rendre les 158 paquets du verrou, et la clôture les 158 du `.buildinfo` | une requête externe à accord nommé : `InRelease` et `Packages.xz` de trixie au 05/11, sur `snapshot.debian.org`, environ 10 Mo (**extrapolation** sur la taille du 21/11). Les clés sont reprises du trousseau en cache de la 07d, empreintes recomparées |
| **Partiel** | (ii) seul, sur les strophes du 21/11 dont la version égale celle du verrou | aucune requête. Le nombre de strophes manquantes est inconnu d'avance. Sans (i), le verrou bookworm s'écrit **« candidat, jugé à D »**, et la phrase du dessin « l'écart des deux résolveurs tombe » n'est pas revendiquée |

## Lieu et étapes

Hôte seul, sans pod. Le chroot est extrait sans root (`unshare --map-auto --map-root-user`, comme `d12-t.sh`, ligne 50). Les nœuds de `dev/` sont exclus. Tout tourne réseau coupé (`-n -m`), avec un témoin négatif. Dossier de travail : `~/.cache/supply-chain-poc/16/l2`, effacé à la fin par `find <chemin littéral> -delete`.

| Étape | Contenu | Accord |
|---|---|---|
| `index` | seulement si « Complet » : deux fichiers de trixie au 05/11, `gpgv` (trousseau de la 07d, `--homedir` et `--keyring` explicites), sha256 du `Packages.xz` lu dans l'`InRelease` vérifié | nommé |
| `temoin` | trixie, depuis les couches locales : (i) si l'index est là, (ii) dans tous les cas | accord du 18/11 (hôte, sans réseau) |
| `tirage` | `crane blob` anonyme de la couche `1690067a` dans le **vrai Zot** (lecture seule, par digest), 684 636 160 octets | nommé : le vrai Zot est lu par le réseau |
| `verrou` | bookworm : (i), (ii), F, puis le verrou candidat sous `debian12/verrou-deb.txt` | accord du 18/11 |

L'étape `tirage` sort de l'accord du 18/11, qui ne couvre que le local sans réseau. Elle figurera, commande comprise, dans la liste montrée au lancement.

## Prédictions

Chaque contrôle arrête le script, fermé, s'il échoue.

| N° | Prédiction | Confiance |
|---|---|---|
| L2-1 | Les sha256 des trois `InRelease` de `16/d12` sont égaux à ceux que cite la provenance de B (lus dans les fichiers, jamais recopiés) | haute |
| L2-2 | Témoin négatif du réseau : sous `unshare -n`, une connexion vers `snapshot.debian.org` échoue | haute |
| L2-3 | Couches locales de la graine : sha256 égaux à leur nom ; le chroot trixie s'extrait ; son `dpkg/status` liste les paquets du chroot de la graine | haute |
| L2-4 | Témoin (ii), trixie : la clôture calculée par le **`dpkg-genbuildinfo` du chroot lui-même** (`--admindir` sur un statut synthétique), et non par un portage, rend les 158 noms et versions du `.buildinfo`. Si l'outil refuse de tourner hors d'un vrai arbre de build, portage ligne à ligne du script, avec ses numéros de ligne cités | moyenne |
| L2-5 | Témoin (i), trixie (forme complète seulement) : l'apt du chroot trixie, avec les options de sbuild, rend **0 ligne `Upgr` ou `Remv`**, et les lignes `Inst` couvrent les paquets du verrou absents du chroot, sans un de plus | moyenne |
| L2-6 | Tirage : le blob tiré a pour sha256 `1690067a…` et 684 636 160 octets ; il contient `opt/sbuild/bookworm-amd64.tar`, dont le sha256 vaut le chroot intérieur `a63a4833…` du journal de B | haute |
| L2-7 | Chroot bookworm : apt en 2.6.2 ; `dpkg/status` à **141 paquets installés**, égaux en noms et versions à `debian12/chroot-bookworm.txt` ; `sources.list` à deux lignes (`main`, puis `-security`), ordre repris dans la simulation | haute |
| L2-8 | Simulation bookworm, étape principale (paquet factice : `debhelper-compat (= 13), nodejs`) : 0 ligne `Upgr` ou `Remv`. `nodejs` et `libnode108` sont pris dans `-security`, en `18.20.4+dfsg-1~deb12u3` (version plus haute que `~deb12u2` de `main`, lue dans les deux index) | moyenne |
| L2-9 | Simulation de l'étape fakeroot : F = {`fakeroot 1.31-1.2`, `libfakeroot 1.31-1.2`} ; aucun des deux n'est dans la clôture (ii) | moyenne |
| L2-10 | Verrou candidat : aucun de `apt`, `libapt-pkg6.0`, `gpgv`, `debian-archive-keyring`, et aucun `golang-*` | haute |
| L2-11 | Les lignes du verrou dont le paquet est déjà dans le chroot sont **égales à l'octet** aux lignes de `chroot-bookworm.txt`. Même règle qu'en L1b pour les 8 versions égales dans les deux sources : le chemin suit `apt-get download --print-uris` | haute |
| L2-12 | Taille du verrou : de l'ordre de 160 lignes, IBD plus F. C'est une **extrapolation** sur les 158 de trixie : un écart n'est pas un échec | basse |

### Issues écrites d'avance

| Issue | Lecture |
|---|---|
| L2-4 échoue (la clôture ne rend pas les 158) | la méthode (ii) est en cause, pas bookworm ; arrêt avant le tirage, consignation, rien n'est écrit dans `debian12/` |
| L2-5 échoue | la simulation ne rejoue pas sbuild ; le verrou bookworm s'écrit « candidat, jugé à D » |
| dépendance non satisfaite en L2-8 | **pas de repli** automatique sur l'apt 3.0.3 de la graine : arrêt, et question au propriétaire |
| L2-9 : F diffère | F mesuré est gardé ; la prédiction est notée en écart |

## Temps

Environ 20 min de script, téléchargement compris. C'est une **extrapolation** : deux extractions de 0,7 Go et deux simulations hors ligne, sans mesure antérieure de ces gestes.

## Après L2

P : l'artefact de packaging bookworm (changelog `1.0.0-4~deb12u1`, verrou), puis la fermeture, comme C6. Les dossiers `16/d12` et `16/j2/d12-gnupg` sont gardés jusqu'à la fin de L2.

## Question au propriétaire

La forme du témoin trixie, posée seule. La question du lancement viendra ensuite, avec la liste des commandes : le tirage dans le vrai Zot y figurera.
