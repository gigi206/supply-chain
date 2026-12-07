# Brique 16, Debian 12 : premier relevé de l'index de bookworm (prédictions, à sec)

Écrit le 07/12/2026, à partir de 09:45:50Z, sur le « continue » du propriétaire qui suit le `/compact`. Ce « continue » ne vaut que la préparation à sec. **Rien n'est lancé**, aucune requête externe n'est faite, aucun script n'est écrit. Le relevé demande un accord nommé. Le script sera écrit après l'accord, commité, relu par le conseiller, recommité, puis lancé.

La direction a été relue par le conseiller avant l'écriture. Le texte de ce fichier ne l'est pas encore.

Suite du [cadrage](d12-cadrage.md) (point 4 et « Suite à préparer à sec »).

## Ce que le relevé doit dire

1. **Le Go de Debian est-il une option pour bookworm ?** Le critère est écrit plus bas, avant toute lecture.
2. **Ce que le dessin des tâches devra connaître**, lu dans les mêmes fichiers, sans requête de plus :
   - `nodejs`, l'autre `Build-Depends` du paquet de la 07d ;
   - `debhelper`, car le paquet exige `debhelper-compat (= 13)` ;
   - `apt` et `gpgv` de bookworm, les vérificateurs du point 7 ;
   - les 158 noms du [verrou de trixie](../../07d-deb-go126/packaging/verrou-deb.txt) : présents ou absents dans bookworm, et lignes identiques en chemin et sha256.

Le verrou de bookworm sera écrit avec ces index, quelle que soit la chaîne Go retenue. C'est pourquoi le relevé sert même s'il ferme l'option du Go de Debian.

## Critère du Go de la distribution, écrit avant la lecture

Ce qui est lu dans le dépôt :

- `poc/sample-app/go.mod` exige `go 1.24`.
- La 07d est née d'un constat : le deb compilé par `golang-1.24-go` 1.24.4-1 de trixie porte `GO-2026-6859` sur `stdlib@1.24.4`, en classe C, sans VEX possible ([README de la 07d](../../07d-deb-go126/README.md), lignes 16 à 18 ; [relevé de la 07c](../../07c-reconstruction-go/resultats/deb-go-6859.log), lignes 12 à 18).
- Le dépôt ne mesure qu'une version exempte de ce défaut : Go 1.26.11, dans l'image `f5e6bcb0` (même relevé, ligne 18). Les versions corrigées des autres branches de Go ne sont pas lues dans le dépôt.
- La chaîne deb en service compile avec Go amont 1.26.11 dans le chroot (voie a de la 07d, décision du 26/11). La variante bookworm par défaut reprend donc Go amont, quel que soit ce relevé.

| Plus haute version de `golang-X.Y-go` lue (`main` et rétroportages) | Le Go de Debian est-il une option ? |
|---|---|
| sous 1.24 | **Non** : `go.mod` l'exclut |
| de 1.24 à 1.26.10 | **Pas sans nouvelle mesure** : aucune n'est établie exempte de `GO-2026-6859` dans le dépôt. La 07d a écarté ce cas pour trixie ; la session ne le recommanderait pas |
| 1.26.11 ou plus | **Option réelle**, à poser au propriétaire avec le dessin des tâches, face à Go amont |

Prédiction (R8 ci-dessous) : la première ou la deuxième ligne. **Le relevé fermerait alors l'option ; il ne l'ouvrirait pas.**

## Instantané : la règle du choix

- **Règle** : l'instantané de la chaîne trixie en service, lu dans les pipelines signées : `20261105T000000Z`.
  - [`prefetch-deb-sample-app.signee.yaml`](../auto-amorcage/pipelines/prefetch-deb-sample-app.signee.yaml), ligne 19 ;
  - [`builder-sbuild.signee.yaml`](../auto-amorcage/pipelines/builder-sbuild.signee.yaml), lignes 19 et 256 ;
  - [`07d/fermetures/prefetch-deb-sample-app.signee.yaml`](../../07d-deb-go126/fermetures/prefetch-deb-sample-app.signee.yaml), ligne 19.
- J1 a déjà tiré l'`InRelease` de bookworm à cet horodatage (P8). Il est gardé dans le cache de l'hôte (`~/.cache/supply-chain-poc/16/j1/index/debian12-InRelease`), et J2 l'a vérifié (Q5 : trois `VALIDSIG`).
- **Contrôle fort** : le sha256 du nouvel `InRelease` doit égaler celui de J1, soit `77737fa4b34f2693e982cc9ee35736816c35a7778fc2d326cc1bbf5b301fe1aa` (lu dans le fichier du cache). S'il l'égale, le verdict de J2 se reporte sur lui.
- Lu localement dans ce même `InRelease` (`Version: 12.15`, `Date: Sat, 11 Jul 2026 10:16:37 UTC`, `Suite: oldstable`) : `main/binary-amd64/Packages.xz` fait 8 790 396 octets, sha256 `9e0b5aabb2465b3d2e7a7fe27f9913846277833f7a2826e7767acccff5b588c5`.

## Gestes prévus (après accord nommé seulement)

**Un seul hôte : `snapshot.debian.org`.** Quatre fichiers, en HTTPS, sous `https://snapshot.debian.org/archive/debian/20261105T000000Z/` :

1. `dists/bookworm/InRelease` ;
2. `dists/bookworm/main/binary-amd64/Packages.xz` ;
3. `dists/bookworm-backports/InRelease` ;
4. `dists/bookworm-backports/main/binary-amd64/Packages.xz`, si l'`InRelease` des rétroportages est servi et signé.

**Redirections** : le geste est celui de `lire()` dans [`j1-releve.sh`](../j1-releve.sh) (lignes 123 à 141). curl ne prend pas `-L`. Une réponse 3xx n'est suivie qu'une fois, et seulement vers le même hôte. J1 a relevé un 302 vers `/file/…` (P8). La question nommera donc **deux requêtes au plus par fichier, huit au total**. Le chemin résolu est noté au journal.

**Clés** : aucune clé n'est retéléchargée.

- Le trousseau est refait depuis les trois `.asc` gardés par J2 (`archive-key-12.asc`, `archive-key-13.asc`, `release-12.asc`, sous `~/.cache/supply-chain-poc/16/j2/reseau/`).
- Il est écrit dans un nouveau dossier `~/.cache/supply-chain-poc/16/j2/d12-gnupg`. gpg et gpgv y tournent avec `--homedir` et `--keyring` explicites.
- Avant tout `gpgv`, les empreintes primaires sont comparées à celles de [`j2-reseau.log`](j2-reseau.log), lues dans le fichier (lignes 19 et 21 à 23), jamais recopiées à la main.
- Le journal ne garde que `VALIDSIG`, `NO_PUBKEY`, `ERRSIG`, `BADSIG` et les identifiants. Jamais `GOODSIG` ni `uid`.

**Intégrité** : chaque `Packages.xz` est contrôlé par le sha256 et la taille lus dans l'`InRelease` vérifié, puis décompressé dans le dossier de travail.

**Dossier de travail** : `~/.cache/supply-chain-poc/16/d12`. Environ 9 Mo compressés pour `main`, plus les rétroportages, et quelques dizaines de Mo une fois décompressés. Rien dans `/tmp`. **Sort** : il est gardé jusqu'à la fin du dessin des variantes, qui lira ces index pour le verrou de bookworm. Il sera ensuite effacé par `find <chemin littéral> -delete`. `d12-gnupg` suit le même sort.

**Ce que l'accord ne couvrira pas** : aucun `.deb`, aucun autre hôte, aucun `kubectl`, ni VM, ni pod, ni Zot, ni `gh`, ni signature, ni installation.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| R1 | Seul `snapshot.debian.org` est joint ; chaque redirection éventuelle reste sur cet hôte ; aucune erreur de curl | haute |
| R2 | L'`InRelease` de bookworm a le sha256 de J1 (`77737fa4b34f2693…`) | haute (instantané immuable) |
| R3 | Les trois empreintes primaires recalculées égalent celles de `j2-reseau.log` ; trois `VALIDSIG` sur l'`InRelease` de bookworm, par ces trois clés | haute |
| R4 | `main/binary-amd64/Packages.xz` a le sha256 et la taille lus dans l'`InRelease` | haute |
| R5 | L'`InRelease` de `bookworm-backports` est servi à cet horodatage, signé par les deux clés « archive » seulement (comme `trixie-backports` dans la 07d), avec un champ `Valid-Until` déjà passé | moyenne. **Son absence est un résultat, pas un échec** : le relevé de `main` vaut sans lui |
| R6 | Dans `main`, `golang-go` dépend d'une branche de Go sous 1.24 ; aucun `golang-X.Y-go` de `main` n'atteint 1.24 | moyenne (la session croit se souvenir de 1.19 ; **non lu**) |
| R7 | Dans les rétroportages, aucun `golang-X.Y-go` n'atteint 1.26.11 | moyenne ; qu'une branche de 1.24 à 1.26 y soit présente : **inconnu** |
| R8 | Selon le critère, le Go de Debian n'est pas une option sans nouvelle mesure (ligne 1 ou 2 du tableau) | moyenne |
| R9 | `nodejs` est présent dans `main` | haute ; sa version : non prédite |
| R10 | `debhelper` de `main` est en version 13 ou plus (il connaît donc `debhelper-compat (= 13)`) | haute |
| R11 | Au moins un des 158 noms du verrou est absent de bookworm (`main` et rétroportages) | haute (bibliothèques renommées entre les deux versions) |
| R12 | Au plus dix lignes du verrou sont identiques en chemin et sha256 dans bookworm | moyenne |

**Énumération de Go** : le motif retient tous les paquets `golang-go` et `golang-[0-9]*-go` des deux index, avec leur version et leur `Depends`. Ce n'est pas une liste fixe : celle de la 07d nommait six paquets propres à la 1.26 de trixie.

**Seulement relevés, sans prédiction** : versions d'`apt`, de `gpgv`, de `nodejs` et de `debhelper` ; `Date` et `Valid-Until` de chaque `InRelease` ; liste des noms du verrou absents.

## Limites nommées

- **Les poches `bookworm-security` et `bookworm-updates` ne sont pas lues.** La première vient d'une autre archive, signée par des clés qui n'ont pas d'ancre dans le dépôt. La seconde n'est pas nécessaire au critère. La phase du support de sécurité de bookworm n'est pas établie par ce relevé (doc 04, point 2 du cadrage).
- **Un `Valid-Until` passé dans les rétroportages** ne gêne pas `gpgv`, mais gênerait `apt`. L'effet sur la chaîne (`prefetch-deb` lit l'index sans `apt`) se lira au dessin des tâches.
- **Présence d'un nom ne veut pas dire que la résolution tient** : les dépendances de bookworm ne sont pas résolues par ce relevé. C'est le travail du verrou.
- **Go amont dans un chroot bookworm** n'est pas mesuré ici.

## Question à poser après le commit de ce fichier

Accord nommé pour le relevé : un hôte (`snapshot.debian.org`), quatre fichiers, huit requêtes au plus, aucun `.deb`, clés reprises du cache de J2, dossier gardé jusqu'à la fin du dessin.
