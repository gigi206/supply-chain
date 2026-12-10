# Brique 16, Ubuntu 24.04 : premier relevé de noble et de l'image d'amorce (prédictions, à sec)

Ce document a été écrit le 10/12/2026, à partir de 20:52:54Z (`date -u`). Il suit le « continue » du propriétaire de 20:49:41Z (journal de la session). Ce « continue » ne vaut que la préparation à sec.

**Rien n'a été lancé** : aucune requête externe, aucun script écrit. Le relevé demande un accord nommé. Le script sera écrit après l'accord, puis commité, relu par le conseiller, recommité, et enfin lancé. Le conseiller a relu l'orientation avant l'écriture.

Ce relevé fait suite au [cadrage](u24-cadrage.md) : réponse « Garder ubuntu:24.04 (A) », section « Suite ». Il prend pour modèle [`d12-releve-predictions.md`](d12-releve-predictions.md).

## Ce que le relevé doit dire

1. **Le Go d'Ubuntu offre-t-il un plan de sortie à Go amont ?** On reprend le critère de bookworm tel quel (voir plus bas), lu sur les trois poches (`noble`, `noble-updates`, `noble-security`), dans `main` et dans `universe`.
2. **Les composants.** Le filtre de `prefetch-deb` n'admet que `pool/main` et `pool/updates/main` ([`u24-cadrage.md`](u24-cadrage.md)). Pour chaque paquet utile, on note sa poche et son composant.
3. **Les outils de noble, utiles au point ouvert de l'égalité de couche** : versions de `mmdebstrap`, `sbuild`, `libsbuild-perl`, `uidmap`, `iproute2` (les cinq noms d'`inclure` de la pipeline bookworm, [`builder-sbuild.yaml`](../debian12/pipelines/builder-sbuild.yaml), ligne 631), `apt` et `dpkg`. Ces versions sont lues **sans critère**. La comparaison avec la VM de rejeu (mmdebstrap 1.5.7-1+deb13u1, sbuild 0.89.3+deb13u4) est faite par le script, mais elle ne tranche rien : le dessin le fera.
4. **Les paquets du chroot** :
   - `nodejs`, l'autre dépendance de construction (`Build-Depends`) du paquet ;
   - `debhelper`, puisque le paquet exige `debhelper-compat (= 13)` ;
   - les 141 noms de [`chroot-bookworm.txt`](../debian12/chroot-bookworm.txt) : on compte ceux qui sont absents de noble, sans critère.
5. **L'image d'amorce** : quel digest de `docker.io/library/ubuntu:24.04` proposer à l'épinglage. La règle est écrite plus bas. Le **tirage** de l'image n'est **pas** dans cet accord.

## Critère du Go de la distribution, repris de bookworm

Ce critère est lu dans [`d12-releve-predictions.md`](d12-releve-predictions.md) (section « Critère », relue par le conseiller le 07/12). Il est repris sans changement :

| Plus haute version de `golang-X.Y-go` lue (trois poches, `main` et `universe`) | Le Go d'Ubuntu est-il une option ? |
|---|---|
| sous 1.24 | **Non** : `go.mod` l'exclut |
| de 1.24 à 1.26.10 | **Pas sans nouvelle mesure** : le dépôt n'en établit aucune exempte de `GO-2026-6859` |
| 1.26.11 ou un correctif plus récent de la branche 1.26 | **Plan de sortie possible** pour Go amont. Ce n'est pas une option à reposer : la décision de la 07d vaut aussi ici |
| 1.27 ou plus | **Pas sans nouvelle mesure** |

Le relevé ne rouvre pas, dans aucun cas, le choix de Go amont.

## Instantané : la règle, écrite avant la lecture

Sous A, c'est l'image `ubuntu:24.04` qui installe les outils, par apt ou `dpkg -i`, depuis le miroir. Pour la 06, l'amorce `debian:trixie-20261104-slim` a été appariée à l'instantané `20261105T000000Z`, soit le jour suivant ([README de la 06](../../06-deb-sbuild/README.md), lignes 61 et 117). Aucune règle n'est écrite là-bas ; ce précédent est lu par la session : l'instantané est postérieur à l'image.

- **Règle** : un seul horodatage pour les trois poches, `T = 20261210T000000Z`. C'est le jour de la question à 00:00Z, fixé dans le script avant le lancement. L'image proposée devra avoir une annotation `org.opencontainers.image.created` **antérieure ou égale à T**.
- **`noble`** est une poche figée depuis le 25/04/2024 (`Date` lue dans le cache de J1). **Contrôle fort** : à T, son `InRelease` doit avoir le sha256 de celui que J1 a tiré à `20261105T000000Z`. Ce sha256 est lu dans le fichier du cache (`~/.cache/supply-chain-poc/16/j1/index/ubuntu2404-InRelease`), jamais recopié : `cdb2f31d…`.
- **`noble-updates`** à T : il n'y a pas de contrôle fort, car l'`InRelease` est neuf. J2 avait lu celui du 05/11 (`Date` du 04/11/2026 à 22:21:27Z). Le nouveau doit avoir une `Date` comprise entre celle-là et T.
- **`noble-security`**, sur `snapshot.ubuntu.com/ubuntu/` : **jamais lu**. Il n'y a pas de contrôle fort, et son absence sur cet hôte est un résultat. `security.ubuntu.com` reste hors de l'accord.

## Image : la règle du digest, écrite avant la lecture

- **Digest du verdict** : `docker.io/library/ubuntu:24.04` a été relevé par J1 le 04/12 ([`j1-images.log`](j1-images.log), ligne 24). Son index est `sha256:168a88cc…`, `created` le 2026-11-20. Le script lit ce digest dans le journal, jamais à la main.
- **Règle** :
  - si l'index `168a88cc…` est encore servi par digest, c'est lui qui est proposé ;
  - sinon, on propose l'index que sert aujourd'hui l'étiquette `24.04`, avec son `created` ;
  - dans les deux cas, `created` doit être antérieur ou égal à T.
- **Ce qui est lu** : manifestes seulement, par `crane digest` et `crane manifest`, pour l'index et pour le manifeste amd64. crane vient de mise (`go-containerregistry` 0.20.6).
- **Ce qui n'est pas fait** : ni couche, ni config (ce sont des blobs), ni mode verbeux. Cela corrige l'écart de J1. Le nombre de requêtes de crane n'est donc **pas compté**.
- `cosign tree` n'est pas relancé : il a trouvé 0 entrée le 04/12.

## Gestes prévus (après accord nommé seulement)

**Hôtes** : `snapshot.ubuntu.com`, puis `auth.docker.io` et `index.docker.io` pour crane.

**Fichiers sur `snapshot.ubuntu.com`**, en HTTPS, sous `https://snapshot.ubuntu.com/ubuntu/20261210T000000Z/dists/` :

| Poche | Fichiers | Taille compressée (lue dans le cache) |
|---|---|---|
| `noble` | `InRelease`, `main/binary-amd64/Packages.xz`, `universe/binary-amd64/Packages.xz` | 1 401 160 et 15 037 908 octets (`InRelease` de J1) |
| `noble-updates` | les trois mêmes | de l'ordre de 1,4 et 1,7 Mo au 05/11 (`InRelease` de J2) ; à T, lues dans le nouvel `InRelease` |
| `noble-security` | les trois mêmes, si l'`InRelease` est servi et signé | non lue |

Cela fait **neuf fichiers au plus**, avec **deux requêtes au plus par fichier**, soit dix-huit au total. Les redirections suivent le geste de `lire()` de [`j1-releve.sh`](../j1-releve.sh) (lignes 124 à 141) : pas de `-L`, une redirection au plus, et seulement vers le même hôte. J1 et J2 ont reçu un 200 direct pour les `InRelease` de cet hôte ([`j2-reseau.log`](j2-reseau.log), lignes 40 et 50). Pour les `Packages.xz`, la réponse n'est pas connue.

**Délais** : 30 s pour un `InRelease`, 300 s pour un `Packages.xz`, 60 s pour chaque appel de crane.

**Clé** : rien n'est retéléchargé.
- Le trousseau utilisé est la copie de J2 (`~/.cache/supply-chain-poc/16/j2/locale/ubuntu.gpg`). Avant tout `gpgv`, son sha256 est comparé au préfixe écrit dans [`j2-predictions.md`](j2-predictions.md) (ligne 34), lu dans le fichier.
- `gpgv` tourne avec `--homedir` et `--keyring` explicites.
- Le journal ne garde que `VALIDSIG`, `NO_PUBKEY`, `ERRSIG`, `BADSIG`, `EXPKEYSIG`, `REVKEYSIG`, `EXPSIG`, et les identifiants. Jamais `GOODSIG` ni `uid`.

**Intégrité** : chaque `Packages.xz` est contrôlé par le sha256 et la taille lus dans l'`InRelease` vérifié, puis décompressé. Une fois décompressés, `main` et `universe` de `noble` font 7 165 069 et 73 379 142 octets, et ceux de `noble-updates` au 05/11 font 7 618 808 et 10 641 823 octets (tailles lues dans les `InRelease` du cache).

**Dossier** : `~/.cache/supply-chain-poc/16/u24`, créé avant toute redirection de sortie. Il contiendra environ 25 Mo compressés et de l'ordre de 100 Mo décompressés (extrapolé des tailles du 05/11). Rien n'ira dans `/tmp`. Le dossier est **gardé** jusqu'à l'écriture du verrou de noble, puis effacé par `find <chemin littéral> -delete`.

**Ce que l'accord ne couvrira pas** :
- aucun `.deb`, aucune couche ni config d'image ;
- aucun autre hôte : ni `security.ubuntu.com`, ni serveur de clés, ni Launchpad ;
- ni le tirage de l'image, ni la santé de noble ou de son nodejs au doc 04, ni le second canal de la clé ;
- aucun `kubectl`, aucune VM, aucun pod, rien dans Zot, pas de `gh`, aucune signature, aucune installation.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| U1 | Seuls `snapshot.ubuntu.com`, `auth.docker.io` et `index.docker.io` sont joints. Aucune redirection ne quitte son hôte. Aucune erreur de curl ni de crane | haute pour curl. Pour crane, rien ne la contrôle en dehors des codes de retour, puisqu'il tourne sans mode verbeux |
| U2 | L'`InRelease` de `noble` à T a le sha256 de J1 (`cdb2f31d…`) | haute (poche figée) |
| U3 | Le sha256 de la copie du trousseau égale le préfixe de J2. Chaque `InRelease` servi porte un `VALIDSIG` par `…871920D1991BC93C` | haute |
| U4 | L'`InRelease` de `noble-updates` est servi à T. Sa `Date` est postérieure au 04/11/2026 à 22:21:27Z et antérieure à T. Son sha256 diffère de celui du 05/11 | moyenne |
| U5 | L'`InRelease` de `noble-security` est servi par `snapshot.ubuntu.com/ubuntu/` à T et signé par la même clé | moyenne. **S'il est absent, c'est un résultat, pas un échec** |
| U6 | Chaque `Packages.xz` tiré a le sha256 et la taille lus dans son `InRelease` | haute |
| U7 | Aucun champ `Valid-Until` dans les `InRelease` lus | moyenne (Q9 de J2 ne couvrait que `noble-updates`) |
| U8 | Selon le critère, noble n'offre pas de plan de sortie à Go amont (ligne 1 ou 2 du tableau) | basse. Versions de Go dans noble : **non lues** |
| U9 | `nodejs` est présent dans au moins une poche, dans `main` ou dans `universe`. Sa version et son composant sont relevés | haute pour la présence ; composant non prédit |
| U10 | `debhelper` est en version 13 ou plus | haute |
| U11 | Les cinq noms d'`inclure` sont présents dans noble. La version amont de `mmdebstrap` diffère de 1.5.7 | haute pour la présence ; **moyenne** pour la version (non lue) |
| U12 | Versions d'`apt` et de `dpkg` relevées, sans critère | relevé |
| U13 | Au moins un des 141 noms de `chroot-bookworm.txt` est absent de noble (bibliothèques renommées) | moyenne ; le compte est relevé |
| U14 | L'index `168a88cc…` est encore servi par digest. L'étiquette `24.04` sert aujourd'hui un autre index | moyenne pour chacun des deux |
| U15 | Selon la règle, le digest proposé est `168a88cc…`, avec un `created` du 2026-11-20, antérieur à T | moyenne (dépend d'U14) |

**Énumération de Go** : le motif retient tous les paquets `golang-go` et `golang-[0-9]*-go` des six index, avec leur version et leur `Depends`. Ce n'est pas une liste fixe.

## Limites

- Le Go venu de `noble-security` est vu seulement si cette poche est servie (U5).
- L'ancre de la clé reste le paquet `ubuntu-keyring` de l'hôte seul (J2, partie A). Le second canal est hors de l'accord.
- Le relevé ne dit rien de l'égalité de couche. Il donne seulement les versions d'outils que le dessin comparera.
- La taille décompressée totale est **extrapolée** à partir des tailles du 05/11. La taille réelle sera notée.

## Relectures

- Le conseiller a relu l'orientation avant l'écriture.
- La relecture du texte se fait après le commit.
