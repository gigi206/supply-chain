# Brique 16, Debian 12 : L2, verrou bookworm, prédictions

Écrit le 07/12/2026, à sec, après « continue » du propriétaire. Ce mot ne vaut que la préparation.

- **Lectures faites** : le dépôt, et les couches **locales** de la graine `sbuild-debian13@627a3614` (racine `999a0ae4`, chroot trixie `afb00709`), lues par `tar -xOf`.
- **Rien d'autre** : aucune requête, aucun pod, aucune lecture du vrai Zot, aucune VM, aucune signature.
- **Relectures** :
  - le conseiller a relu l'approche avant l'écriture ;
  - il a relu la première version (`14e877e2`) et relevé deux points bloquants : L2-1 était fausse, et le témoin « partiel » n'était pas défini. Les deux sont corrigés ici, avec ses autres points ;
  - il a relu la deuxième version (`284834e2`) : méthode tenue, lancement recommandable, deux lectures locales à faire avant la question (faites : 158 lignes dans le seul index du 21/11, lecture anonyme du dépôt neuf déjà réussie en B) et des retouches ;
  - ces retouches ne sont pas relues.
- **Rien n'est lancé.** Le script s'écrit après l'accord. Il est ensuite commité, relu par le conseiller, puis lancé.

## Ce que L2 doit produire

Le jalon L2 du [dessin](d12-dessin.md) (ligne 108) : le **verrou** bookworm, c'est-à-dire la liste des paquets que `construire-deb` passera à sbuild par `--extra-package`. Format : celui de [`07d/packaging/verrou-deb.txt`](../../07d-deb-go126/packaging/verrou-deb.txt), soit nom, version, architecture, sha256, taille et chemin, une ligne par paquet.

Le verrou se bâtit en deux temps. Sur trixie, la vérité est connue ; elle sert de témoin.

1. **(i) Ce qu'apt installe** : les lignes `Inst` de l'apt 2.6.2 du chroot bookworm, posé sur son propre `dpkg/status`, hors ligne, sur l'index gardé sous `16/d12`. L'appel rejoue celui de sbuild (section suivante), pas `apt-get build-dep`.
2. **(ii) Ce que le `.buildinfo` déclarera** : la clôture `Installed-Build-Depends` de `dpkg-genbuildinfo`, calculée sur le chroot plus **tout** ce que sbuild installe avant le build, F compris (voir fakeroot).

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
| `Sbuild/Build.pm` ; `Sbuild/ResolverBase.pm` | 1008, 1009 ; 970, 999, 1151 | la version comparée est celle de **dpkg-dev**, lue dans `/var/lib/dpkg/status` **du chroot** (`dump_build_environment`, puis `get_dpkg_status`) |
| `Sbuild/Build.pm` | 2544 à 2564 | `fakeroot:native` est installé si cette version est **antérieure à 1.22.12** |
| `/usr/bin/dpkg-genbuildinfo` (racine, dpkg-dev de trixie) | 409, 173 | option `--admindir`, lue pour le statut |

### Constat nouveau : fakeroot

- Le dpkg-dev du chroot bookworm est en **1.21.23** (`debian12/chroot-bookworm.txt`), donc antérieur à 1.22.12. sbuild y installera `fakeroot:native` dans une étape à part, avant `dpkg-buildpackage`.
- `fakeroot` n'est ni dans le chroot bookworm (0 ligne), ni dans le verrou trixie (0 ligne). Le dpkg de trixie passe le seuil, et `Rules-Requires-Root: no` y évite fakeroot.
- Index bookworm en cache : `fakeroot 1.31-1.2` dépend de `libfakeroot` et de `libc6`.
- `debhelper 13.11.4` ne dépend pas de fakeroot (champ `Depends` lu dans l'index). fakeroot ne devrait donc pas figurer dans les `Installed-Build-Depends`, même s'il est installé.

**Conséquence** : sur bookworm, le critère du dessin (ligne 93, « verrou égal aux `Installed-Build-Depends` ») ne peut pas tenir tel quel. Le critère proposé pour D devient :

> verrou = `Installed-Build-Depends` ∪ F

F est l'ensemble des paquets installés par l'étape fakeroot et absents de la clôture. Prédiction : F = {`fakeroot`, `libfakeroot`}. F est **prédit, jugé à D** : la simulation dit ce qu'apt installerait, pas que sbuild joue l'étape fakeroot. Le dessin recevra un additif à la consignation.

### Le témoin trixie est entier et local

- **Vérité** : `~/.cache/supply-chain-poc/07d/deb-go-4/lintian/sortie/sample-app_1.0.0-4_amd64.buildinfo`. Ses `Installed-Build-Depends` valent les 158 lignes du verrou, avec 0 différence (`construction-go-4.sh`, ligne 393).
- **Chroot trixie** : couche locale `afb00709…` (696 924 160 octets), qui contient `opt/sbuild/trixie-amd64.tar`. Son `dpkg/status`, lu le 07/12, compte **122 paquets installés**.
- **Strophes** : sur les 158 lignes du verrou, 114 sont dans ce chroot (nom et version) et 44 hors du chroot. Les **158** ont une strophe de même nom, version, sha256 et chemin dans le **seul** index du 21/11 : **0 manque** (mesure locale du 07/12).
- **Index de l'instantané du verrou** (`20261105T000000Z`, `fermeture-go.sh`, ligne 37) : son `Packages.xz` de trixie a pour sha256 `7778d3e3…` et 9 678 380 octets, valeurs lues dans l'`InRelease` du 05/11 par `prefetch` (journal de B, ligne 151). Le fichier en cache du 21/11 a **le même sha256**. L'index du 05/11 est donc local, sans aucun téléchargement.

Le témoin trixie juge (i) et (ii), sous deux formes, toutes deux locales :
- **ouverte** : l'apt du chroot trixie voit tout l'index du 05/11, comme une simulation libre ;
- **fermée** : il ne voit que les 158 strophes du verrou, comme le build réel.

## Lieu et étapes

Hôte seul, sans pod. Le chroot est extrait sans root (`unshare --map-auto --map-root-user`, comme `d12-t.sh`, ligne 50). Les nœuds de `dev/` sont exclus. Tout tourne réseau coupé (`-n -m`), avec un témoin négatif. Dossier de travail : `~/.cache/supply-chain-poc/16/l2`, effacé à la fin par `find <chemin littéral> -delete`.

| Étape | Contenu | Accord |
|---|---|---|
| `temoin` | trixie, depuis les couches et index locaux : (i) ouverte et fermée, puis (ii) | accord du 18/11 (hôte, sans réseau) |
| `tirage` | `crane blob` anonyme de la couche `1690067a` dans le **vrai Zot** (lecture seule, par digest), 684 636 160 octets | nommé : le vrai Zot est lu par le réseau |
| `verrou` | bookworm : (i), F, (ii), verrou candidat sous `debian12/verrou-deb.txt`, puis boucle fermée | accord du 18/11 |

L'étape `tirage` sort de l'accord du 18/11, qui ne couvre que le local sans réseau. `temoin` tourne avant elle : s'il échoue, rien n'est tiré. Commande du tirage, sur le modèle de `d12-b.sh` (ligne 270) :

```
DOCKER_CONFIG=<dossier vide> SSL_CERT_FILE=<CA du PoC> crane blob "$REG_HOTE/builds/builders/sbuild-debian12@<digest>" > <couche>
```

- Le digest est lu dans `d12-b-build.log` (ligne 136), jamais recopié.
- Aucun compte : B a déjà lu ce dépôt en anonyme, le manifeste (B-16, ligne 242) et les couches `.att` (B-17, ligne 243).
- Aucune écriture dans Zot.

## Prédictions

Chaque contrôle arrête le script, fermé, s'il échoue.

### `temoin` (trixie)

| N° | Prédiction | Confiance |
|---|---|---|
| L2-1 | Témoin négatif du réseau : sous `unshare -n`, une connexion vers `snapshot.debian.org` échoue | haute |
| L2-2 | Couches locales de la graine : sha256 égaux à leur nom ; `dpkg/status` du chroot trixie à 122 paquets installés ; le `Packages.xz` servi à apt (cache du 21/11) a le sha256 `7778d3e3…` lu dans le journal de B (ligne 151) | haute |
| L2-3 | (i) ouverte : l'apt du chroot trixie, avec les options de sbuild, sur l'index du 05/11, rend **0 ligne `Upgr` ou `Remv`**, et des lignes `Inst` égales aux 44 paquets du verrou hors chroot, en noms et versions, sans un de plus | moyenne |
| L2-4 | (i) fermée : même appel, apt ne voit que les 158 strophes du verrou ; mêmes 44 lignes `Inst`, aucune dépendance manquante | haute |
| L2-5 | (ii) : la clôture calculée par le **`dpkg-genbuildinfo` du chroot trixie lui-même** (`--admindir` sur un statut synthétique : statut du chroot plus les strophes des lignes `Inst`, marquées installées) rend les 158 noms et versions du `.buildinfo` | moyenne |

Si l'outil refuse de tourner hors d'un vrai arbre de build, (ii) passe à un portage ligne à ligne du script, avec ses numéros de ligne cités. **Un portage ne vaut que pour la version portée** : le témoin trixie ne validerait pas un portage du script de bookworm. Si le portage sert sur bookworm, le verrou reste « candidat, jugé à D ».

### `tirage` (vrai Zot, lecture)

| N° | Prédiction | Confiance |
|---|---|---|
| L2-6 | Le blob tiré a pour sha256 `1690067a…` et 684 636 160 octets ; il contient `opt/sbuild/bookworm-amd64.tar`, dont le sha256 vaut le chroot intérieur `a63a4833…` du journal de B | haute |

### `verrou` (bookworm)

| N° | Prédiction | Confiance |
|---|---|---|
| L2-7 | Les sha256 des `InRelease` de `16/d12/bookworm` et `16/d12/bookworm-security` sont égaux à ceux que cite la provenance de B (`77737fa4…` et `ae07932d…`, lus dans `d12-b-build.log`, lignes 267 et 268, jamais recopiés). Les `Packages.xz` servis à apt ont le sha256 inscrit dans ces `InRelease`. Aucune source `backports` dans la simulation | haute |
| L2-8 | Chroot bookworm : apt en 2.6.2 ; dpkg-dev en 1.21.23, son `dpkg-genbuildinfo` accepte `--admindir` ; `dpkg/status` à **141 paquets installés**, égaux en noms et versions à `debian12/chroot-bookworm.txt` ; `sources.list` à deux lignes (`main`, puis `-security`), ordre repris dans la simulation | haute |
| L2-9 | Étape `core` (`build-essential:native`) : 0 ligne `Inst`, le paquet est dans le chroot. Simulation de l'étape principale (paquet factice : `debhelper-compat (= 13), nodejs`) : 0 ligne `Upgr` ou `Remv`. `nodejs` et `libnode108` sont pris dans `-security`, en `18.20.4+dfsg-1~deb12u3`, plus haute que `~deb12u2` de `main` (les deux lus dans l'index de `-security`, chemins `pool/updates/main/n/nodejs/`) | moyenne |
| L2-10 | Simulation de l'étape fakeroot, sur le statut qui contient déjà l'étape principale : F = {`fakeroot 1.31-1.2`, `libfakeroot 1.31-1.2`}. Aucun des deux n'est dans la clôture (ii), calculée sur un statut qui les contient | moyenne |
| L2-11 | Verrou candidat : aucun de `apt`, `libapt-pkg6.0`, `gpgv`, `debian-archive-keyring`, et aucun `golang-*` | haute |
| L2-12 | Les lignes du verrou dont le paquet est déjà dans le chroot sont **égales à l'octet** aux lignes de `chroot-bookworm.txt`. Même règle qu'en L1b pour les 8 versions égales dans les deux sources : le chemin suit `apt-get download --print-uris` | haute |
| L2-13 | **Boucle fermée** : l'apt du chroot bookworm ne voit que les strophes du verrou candidat. Les deux étapes rendent les mêmes lignes `Inst`, aucune dépendance manquante, et la même clôture. C'est le critère de D, joué hors ligne | haute |
| L2-14 | Taille du verrou : de l'ordre de 160 lignes, IBD plus F. C'est une **extrapolation** sur les 158 de trixie : un écart n'est pas un échec | basse |

### Issues écrites d'avance

| Issue | Lecture |
|---|---|
| L2-4 ou L2-5 échoue | la méthode est en cause, pas bookworm. Arrêt avant le tirage, consignation, rien n'est écrit dans `debian12/` |
| L2-3 échoue seule | la méthode n'est pas cassée : une résolution libre n'est pas unique. Les écarts sont consignés, puis question au propriétaire ; aucune conclusion automatique |
| dépendance non satisfaite en L2-9 ou L2-10 | **pas de repli** automatique sur l'apt 3.0.3 de la graine : arrêt, et question au propriétaire |
| L2-10 : F diffère | F mesuré est gardé ; la prédiction est notée en écart |
| L2-13 échoue | le verrou candidat n'est pas écrit dans `debian12/` ; consignation, puis question |

## Temps

Environ 15 min de script. C'est une **extrapolation** : deux extractions de 0,7 Go et quatre simulations hors ligne, sans mesure antérieure de ces gestes.

## Après L2

P : l'artefact de packaging bookworm (changelog `1.0.0-4~deb12u1`, verrou), puis la fermeture, comme C6. Les dossiers `16/d12` et `16/j2/d12-gnupg` sont gardés jusqu'à la fin de L2.

## Question au propriétaire

Le lancement de L2, en une question : `temoin` et `verrou` relèvent de l'accord du 18/11 ; `tirage` demande un accord nommé, avec sa commande dans la liste montrée.

## Accord et script

« **Lancer L2 (Reco.)** », à 2026-12-07T20:51:47Z (question à 20:46:32Z, heures lues dans le journal de la session). Le script [`d12-l2.sh`](../d12-l2.sh) et son outil [`d12-l2-outils.py`](../d12-l2-outils.py) ont été écrits après l'accord, puis commités (`dab65481`). Le conseiller les a relus : trois points bloquants et des retouches, appliqués dans `dfb9f697` (retouches non relues).

Écarts aux prédictions, déclarés dans l'en-tête du script avant le lancement :
- L2-5 est jugée sur la forme fermée, celle du build réel ;
- l'index trixie vient de `06/rejeu-entrees/s1-06/hote` : c'est l'`InRelease` du 05/11 lui-même (`0584fba3`, cité par la provenance de B), avec le même `Packages.xz` (`7778d3e3`) que le cache du 21/11 ;
- l'empreinte du chroot intérieur est lue dans `d12-t-banc.log` (ligne 80), car la ligne 136 du journal de B est coupée avant elle.

## Résultats (passage unique du 07/12)

Journal : [`d12-l2-passage1.log`](d12-l2-passage1.log) (renommé avant le second passage), de 21:01:19Z à 21:01:53Z, sur `dfb9f697`. **51 OK, 0 KO, 1 écart.** Le dossier de travail est effacé.

| N° | Issue | Mesure |
|---|---|---|
| L2-1 | **tenue** | `curl` sans réseau : code 6 (nom non résolu) ; interfaces de l'espace : `lo` seule, pour trixie et bookworm |
| L2-2 | **tenue** | couches de la graine égales à leur nom ; chroot trixie à 122 paquets ; `Packages.xz` `7778d3e3` |
| L2-3 | **tenue** | (i) ouverte : 44 lignes `Inst`, égales aux 44 paquets du verrou hors chroot ; 0 `Remv` ou mise à niveau ; dpkg-dev 1.22.22, pas d'étape fakeroot |
| L2-4 | **tenue** | (i) fermée (158 strophes) : mêmes 44 lignes |
| L2-5 | **tenue** | (ii) : le `dpkg-genbuildinfo` du chroot trixie, par `--admindir`, rend les 158 paquets du `.buildinfo`, 0 différence, sous les deux formes. Aucun portage n'a servi |
| L2-6 | **tenue** | tirage anonyme en 1 s (21:01:34Z) : `1690067a…`, 684 636 160 octets ; chroot intérieur `a63a4833…` |
| L2-7 | **tenue** | `InRelease` `77737fa4` et `ae07932d` égaux à la provenance de B ; `Packages.xz` égaux à leur `InRelease` ; 0 ligne `NO_PUBKEY` ; aucune source `backports` |
| L2-8 | **tenue** | 141 paquets égaux à la liste ; apt 2.6.2 ; dpkg-dev 1.21.23 ; `--admindir` présent ; `sources.list` : `main`, puis `-security` |
| L2-9 | **tenue** | core : 0 `Inst` ; principale : 41 `Inst`, dont `nodejs` et `libnode108` en `18.20.4+dfsg-1~deb12u3` |
| L2-10 | **écart** | l'étape fakeroot est jouée, mais apt satisfait `fakeroot:native` par **`pseudo`**, et non par `fakeroot`. F = {`pseudo`, `libpseudo` en `1.9.0+git20220404+2b4b88eb5133-1`, `libsqlite3-0` en `3.40.1-2+deb12u2`}. Aucun des trois n'est dans la clôture |
| L2-11 | **tenue** | 0 paquet exclu |
| L2-12 | **tenue** | 124 lignes du verrou déjà dans le chroot, égales à l'octet à la liste |
| L2-13 | **tenue** | boucle fermée (168 strophes) : mêmes lignes `Inst` aux trois étapes, même clôture, verrou = clôture ∪ F |
| L2-14 | **tenue** | 168 lignes : clôture de 165, plus F de 3 |

**Verrou candidat** : [`debian12/verrou-deb-passage1.txt`](../debian12/verrou-deb-passage1.txt) (renommé avant le second passage), 168 lignes, dont 19 sous `pool/updates/`, sha256 `12ca17e3…`.

## Lecture

- **Le témoin trixie tient**, sauf pour l'étape fakeroot, qu'il n'exerce pas : la méthode reproduit, hors ligne, ce que le build réel de la 07d a installé et déclaré.
- **Sur bookworm, le critère de D change.** Le `.buildinfo` de D devrait déclarer les 165 paquets de la clôture. Le verrou contient en plus F, que sbuild installe pour son étape fakeroot.
- **L'écart de L2-10.** Dans l'index bookworm, `pseudo` déclare `Provides: fakeroot` ; les deux paquets sont `Multi-Arch: foreign`. **Pourquoi apt préfère `pseudo` n'est pas expliqué.** Rien n'a été rejoué pour le savoir, par exemple sans le qualificatif `:native`.
  - La simulation emploie `apt-get satisfy "fakeroot:native"`, et non le paquet factice de sbuild. La dépendance est la même, mais l'équivalence des deux chemins est **déduite**, pas mesurée.
  - Voir le complément ci-dessous : D ne peut pas trancher ce point.
- **Ce que L2 ne prouve pas** : que le sbuild réel installe exactement ces paquets. C'est le rôle de D, qui comparera le `.buildinfo` et les journaux d'installation au verrou.

## Temps

Le script a duré 34 s, pour une extrapolation d'environ 15 min. Du commit des premières prédictions (`14e877e2`, 20:39:45Z) à la fin du script (21:01:53Z) : 22 min 8 s, préparation à sec et relectures comprises. Le début de la préparation n'a pas d'heure mesurée.

## Relecture

La consignation (`76332bcc`) a été relue par le conseiller. Son complément suit ; il n'est pas relu.

## Complément après la relecture du conseiller (après `76332bcc`)

**F n'est pas établi, et le verrou n'est pas encore l'entrée de P.**

- **La simulation ne rejouait pas sbuild pour les étapes core et fakeroot.** `Sbuild/ResolverBase.pm`, lignes 1384 à 1396 (couche `999a0ae4`, lu après le passage) : en build natif, sbuild **retire le qualificatif `:native`** des dépendances du paquet factice. Il installe donc `fakeroot`, sans qualificatif. Le script, lui, a demandé `satisfy "fakeroot:native"` (et `build-essential:native` pour core). J'avais lu la ligne 2563 (`fakeroot:native`) sans lire ce traitement. Le choix de `pseudo` peut venir de là ; ce n'est pas mesuré.
- **D ne peut pas trancher.** Au build, apt ne voit que la fermeture. Si elle ne contient que `pseudo`, son `Provides: fakeroot` peut satisfaire la dépendance : D installerait ce que le verrou contient, quel qu'il soit. L2-13 est circulaire de la même façon. La phrase retirée plus haut (« le build échouera, fermé ») était une déduction non mesurée.
- **Suite** : rejouer core et fakeroot en forme ouverte, avec les chaînes exactes de sbuild, journalisées à côté des anciennes. Cela demande le chroot, donc un second tirage. Le verrou n'est pas retouché à la main. Si `pseudo` reste choisi sans qualificatif, le choix entre `pseudo` et `fakeroot` sera une question au propriétaire.
- **Non relevé** : le tirage anonyme n'a pas été cherché dans l'audit de Zot (Grafana).
- **Dossiers** : `16/d12` et `16/j2/d12-gnupg` sont gardés tant que F n'est pas réglé.
- L2-10 reste un écart. L2-9 (core : 0 ligne `Inst`) tient sur un chemin qui n'est pas celui de sbuild : à rejouer aussi.

## Second passage : prédictions (écrites le 07/12, avant la question)

**Changement du script** : les étapes core et fakeroot demandent les chaînes que sbuild passe à apt en build natif, sans le qualificatif `:native` (`ResolverBase.pm`, lignes 1384 à 1396) : `satisfy build-essential` et `satisfy fakeroot`. Le journal écrit, à côté, la chaîne lue dans `Build.pm` (`fakeroot:native`, ligne 2563) et celle passée à apt. Le reste du script est inchangé : témoin trixie, tirage, verrou, boucle fermée.

**Avant le lancement** : le journal du premier passage devient `d12-l2-passage1.log`, et son verrou `debian12/verrou-deb-passage1.txt` (`git mv`, sans retouche). Le second passage réécrit `debian12/verrou-deb.txt` par le script seul.

| N° | Prédiction | Confiance |
|---|---|---|
| L2-2b | Témoin trixie : mêmes issues qu'au premier passage (pas d'étape fakeroot sur trixie) | haute |
| L2-6b | Tirage : même blob `1690067a…` | haute |
| L2-9b | core (`build-essential`) : 0 ligne `Inst` | haute |
| L2-10b | fakeroot (`fakeroot`) : F = {`fakeroot 1.31-1.2`, `libfakeroot 1.31-1.2`}, hors de la clôture | moyenne |
| L2-13b | Boucle fermée tenue ; verrou de 167 lignes (clôture de 165, plus F de 2), différent du premier passage par F seul | moyenne |

**Issue écrite d'avance** : si apt choisit encore `pseudo` sans qualificatif, le verrou est écrit comme au premier passage, et le choix entre `pseudo` et `fakeroot` devient une question au propriétaire, avant P.

## Second passage : résultats

« **Lancer le passage 2** », à 2026-12-07T21:06:16Z. Avant le lancement : renommage du passage 1 et retouche du script (`496b0fda`), relus par le conseiller ; puis ajout de la mesure L2-13b (`5a93a052`), non relu.

Journal : [`d12-l2.log`](d12-l2.log), de 21:08:34Z à 21:09:11Z, sur `5a93a052`. **53 OK, 0 KO, 0 écart.** Le dossier de travail est effacé.

| N° | Issue | Mesure |
|---|---|---|
| L2-2b | **tenue** | témoin trixie : mêmes issues qu'au passage 1 (44 installés, 158 déclarés, formes ouverte et fermée) |
| L2-6b | **tenue** | tirage anonyme en 2 s (21:08:50Z), même blob `1690067a…` |
| L2-9b | **tenue** | core (`build-essential`) : 0 ligne `Inst` |
| L2-10b | **tenue** | fakeroot (`fakeroot`) : 2 lignes `Inst`, F = {`fakeroot 1.31-1.2`, `libfakeroot 1.31-1.2`}, hors de la clôture (165 paquets) |
| L2-13b | **tenue** | boucle fermée tenue ; verrou de 167 lignes ; face au passage 1 : `pseudo`, `libpseudo` et `libsqlite3-0` retirés, `fakeroot` et `libfakeroot` ajoutés, rien d'autre |

**Verrou** : [`debian12/verrou-deb.txt`](../debian12/verrou-deb.txt), 167 lignes, dont 19 sous `pool/updates/`, sha256 `ca4c668d…`. **C'est lui qui fait foi**, et il est l'entrée de P. Celui du passage 1 reste comme archive.

## Lecture du second passage

- **F est simulé en forme ouverte, avec la chaîne de sbuild** : `fakeroot`, sans qualificatif.
- **Mesuré sur deux passages aux entrées égales**, aux deux chaînes près (core et fakeroot ; core rend 0 ligne `Inst` aux deux passages) : avec `:native`, apt choisit `pseudo` ; sans, il choisit `fakeroot`. Le mécanisme n'est pas lu.
- **Reste jugé à D**, par le journal de sbuild et le `.buildinfo` :
  - que sbuild joue réellement l'étape fakeroot ;
  - qu'il passe bien la chaîne sans qualificatif ;
  - que le `.buildinfo` déclare les 165 paquets de la clôture.
- **Non relevé** : le tirage anonyme dans l'audit de Zot (Grafana).
- **Dossiers** : `16/d12` (68 Mo) et `16/j2/d12-gnupg` sont gardés. P pourra relire les index ; leur effacement sera décidé à la fin de P.

**Temps** : le second passage a duré 37 s. De la réponse (21:06:16Z) à la fin du script (21:09:11Z) : 2 min 55 s, retouche et relecture comprises.

**Relectures** : `b1bc6bbf` et `496b0fda` relus par le conseiller ; `5a93a052` non relu avant le lancement ; consignation relue après `7e6ccb57`, retouches suivantes non relues.
