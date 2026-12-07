# Brique 16, Debian 12 : premier relevé de l'index de bookworm (prédictions, à sec)

Écrit le 07/12/2026, à partir de 09:45:50Z, sur le « continue » du propriétaire qui suit le `/compact`. Ce « continue » ne vaut que la préparation à sec. **Rien n'est lancé**, aucune requête externe n'est faite, aucun script n'est écrit. Le relevé demande un accord nommé. Le script sera écrit après l'accord, commité, relu par le conseiller, recommité, puis lancé.

La direction a été relue par le conseiller avant l'écriture, et le texte après `ade5ca58`. Les retouches qui ont suivi (deux instantanés, plan de sortie au lieu d'option, branche 1.27 bornée, limite de `-security` rattachée au critère, délais) ne sont pas relues.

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
- La chaîne deb en service compile avec Go amont 1.26.11 dans le chroot (voie a de la 07d). La variante bookworm par défaut reprend donc Go amont, quel que soit ce relevé.
- **Pour trixie, la 07d a retenu Go amont alors que `golang-1.26-go` 1.26.11 était dans les rétroportages** (décision du 26/11, [README de la 07d](../../07d-deb-go126/README.md), lignes 160 à 186). Ce qui départageait, d'après la 07d, c'est la traçabilité du compilateur et la reconstruction de l'image à chaque version de Go. Rien de cela n'est propre à trixie.
- **Ce que le relevé de Go sert donc** : savoir si bookworm offre un **plan de sortie** à Go amont, point noté ouvert par la 07d (« aucun plan de sortie mesuré pour Go amont »). Il ne sert pas à rouvrir le choix de la 07d.

| Plus haute version de `golang-X.Y-go` lue (`main` et rétroportages) | Le Go de Debian est-il une option ? |
|---|---|
| sous 1.24 | **Non** : `go.mod` l'exclut |
| de 1.24 à 1.26.10 | **Pas sans nouvelle mesure** : aucune n'est établie exempte de `GO-2026-6859` dans le dépôt. La 07d a écarté ce cas pour trixie ; la session ne le recommanderait pas |
| 1.26.11 ou un correctif plus récent de la branche 1.26 | **Plan de sortie possible** pour Go amont. Ce n'est pas une option à reposer : la décision de la 07d vaut pour bookworm, sauf demande du propriétaire |
| 1.27 ou plus | **Pas sans nouvelle mesure** : aucune version 1.27 n'est mesurée exempte dans le dépôt |

**Limite du critère** : la « plus haute version » ne voit que `main` et les rétroportages. Un `golang-X.Y-go` mis à jour par `bookworm-security` échapperait au relevé (voir les limites).

Prédiction (R8 ci-dessous) : la première ou la deuxième ligne. **Le relevé fermerait alors le plan de sortie par bookworm ; dans aucun cas il ne rouvrirait le choix de Go amont.**

## Instantanés : la règle du choix

Deux horodatages, un par usage. `main` ne change qu'aux versions ponctuelles ; les rétroportages sont une poche mobile. Dans trixie, 1.26.11 est entrée dans les rétroportages le 13/11 à 20:35Z ([`historique-golang-predictions.md`](../../07d-deb-go126/resultats/historique-golang-predictions.md), ligne 26). Lire les rétroportages au 05/11 fermerait donc la troisième ligne du critère par construction.

- **`main`, pour le verrou** : l'instantané de la chaîne trixie en service, lu dans les pipelines signées : `20261105T000000Z`.
  - [`prefetch-deb-sample-app.signee.yaml`](../auto-amorcage/pipelines/prefetch-deb-sample-app.signee.yaml), ligne 19 ;
  - [`builder-sbuild.signee.yaml`](../auto-amorcage/pipelines/builder-sbuild.signee.yaml), lignes 19 et 256 ;
  - [`07d/fermetures/prefetch-deb-sample-app.signee.yaml`](../../07d-deb-go126/fermetures/prefetch-deb-sample-app.signee.yaml), ligne 19.
- J1 a déjà tiré l'`InRelease` de bookworm à cet horodatage (P8). Il est gardé dans le cache de l'hôte (`~/.cache/supply-chain-poc/16/j1/index/debian12-InRelease`), et J2 l'a vérifié (Q5 : trois `VALIDSIG`).
- **Contrôle fort** : le sha256 du nouvel `InRelease` doit égaler celui de J1, soit `77737fa4b34f2693e982cc9ee35736816c35a7778fc2d326cc1bbf5b301fe1aa` (lu dans le fichier du cache). S'il l'égale, le verdict de J2 se reporte sur lui.
- Lu localement dans ce même `InRelease` (`Version: 12.15`, `Date: Sat, 11 Jul 2026 10:16:37 UTC`, `Suite: oldstable`) : `main/binary-amd64/Packages.xz` fait 8 790 396 octets, sha256 `9e0b5aabb2465b3d2e7a7fe27f9913846277833f7a2826e7767acccff5b588c5`.
- **Rétroportages, pour le critère de Go** : `20261207T000000Z`, le jour de la question à 00:00Z, fixé dans le script avant le lancement. `snapshot.debian.org` sert l'état importé le plus récent avant cet horodatage ; la `Date` de l'`InRelease` servi est notée. **Aucun contrôle fort** : aucun `InRelease` des rétroportages de bookworm n'a été lu auparavant. Seuls `gpgv` et les sha256 de l'`InRelease` vérifié tiennent l'intégrité.
- Le verrou de bookworm ne prendra rien aux rétroportages : la chaîne compile avec Go amont, et les autres paquets viennent de `main`.

## Gestes prévus (après accord nommé seulement)

**Un seul hôte : `snapshot.debian.org`.** Quatre fichiers, en HTTPS, sous `https://snapshot.debian.org/archive/debian/` :

1. `20261105T000000Z/dists/bookworm/InRelease` ;
2. `20261105T000000Z/dists/bookworm/main/binary-amd64/Packages.xz` ;
3. `20261207T000000Z/dists/bookworm-backports/InRelease` ;
4. `20261207T000000Z/dists/bookworm-backports/main/binary-amd64/Packages.xz`, si l'`InRelease` des rétroportages est servi et signé.

**Délais** : 30 s pour un `InRelease`, comme `lire()` ; 300 s pour un `Packages.xz`, comme la 07d.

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
| R5 | L'`InRelease` de `bookworm-backports` est servi à `20261207T000000Z`, signé par les deux clés « archive » seulement (comme `trixie-backports` dans la 07d), avec un champ `Valid-Until` | moyenne. **Son absence est un résultat, pas un échec** : le relevé de `main` vaut sans lui |
| R6 | Dans `main`, `golang-go` dépend d'une branche de Go sous 1.24 ; aucun `golang-X.Y-go` de `main` n'atteint 1.24 | moyenne (la session croit se souvenir de 1.19 ; **non lu**) |
| R7 | Dans les rétroportages au 07/12, aucun `golang-X.Y-go` n'atteint 1.26.11 | moyenne ; qu'une branche de 1.24 à 1.26 y soit présente : **inconnu** |
| R8 | Selon le critère, bookworm n'offre pas de plan de sortie à Go amont sans nouvelle mesure (ligne 1 ou 2 du tableau) | moyenne |
| R9 | `nodejs` est présent dans `main` | haute ; sa version : non prédite |
| R10 | `debhelper` de `main` est en version 13 ou plus (il connaît donc `debhelper-compat (= 13)`) | haute |
| R11 | Au moins un des 158 noms du verrou est absent de `main` de bookworm au 05/11 | haute (bibliothèques renommées entre les deux versions) |
| R12 | Au plus dix lignes du verrou sont identiques en chemin et sha256 dans `main` de bookworm au 05/11 | moyenne |

**Énumération de Go** : le motif retient tous les paquets `golang-go` et `golang-[0-9]*-go` des deux index (`main` au 05/11, rétroportages au 07/12), avec leur version et leur `Depends`. Ce n'est pas une liste fixe : celle de la 07d nommait six paquets propres à la 1.26 de trixie.

**Seulement relevés, sans prédiction** : versions d'`apt`, de `gpgv`, de `nodejs` et de `debhelper` ; `Date` et `Valid-Until` de chaque `InRelease` ; liste des noms du verrou absents.

## Limites nommées

- **Les poches `bookworm-security` et `bookworm-updates` ne sont pas lues.** La première vient d'une autre archive, signée par des clés qui n'ont pas d'ancre dans le dépôt. La seconde n'est pas nécessaire au critère. La phase du support de sécurité de bookworm n'est pas établie par ce relevé (doc 04, point 2 du cadrage).
- **Les rétroportages ne servent qu'au critère de Go**, lus une fois au 07/12 : leur `Valid-Until` est noté, sans effet sur la chaîne. Un plan de sortie par eux demanderait plus tard un instantané fixé dans les pipelines, comme la voie (ii) de la 07d.
- **Présence d'un nom ne veut pas dire que la résolution tient** : les dépendances de bookworm ne sont pas résolues par ce relevé. C'est le travail du verrou.
- **Go amont dans un chroot bookworm** n'est pas mesuré ici.

## Question à poser après le commit de ce fichier

Accord nommé pour le relevé : un hôte (`snapshot.debian.org`), quatre fichiers à deux horodatages (`main` au 05/11, rétroportages au 07/12), huit requêtes au plus, aucun `.deb`. Commandes : `curl` (sans `-L`), `gpg --import` et `gpgv` (dossier `16/j2/d12-gnupg`, clés reprises du cache de J2), `sha256sum`, `xz`. Dossier `16/d12` gardé jusqu'à la fin du dessin.

## Résultats (07/12/2026)

Accord : « **Lancer le relevé (Reco.)** », verbatim. Question posée à 2026-12-07T09:49:06Z, réponse à 09:49:21Z (heures du journal de la session, tronquées à la seconde).

Script [`d12-releve.sh`](../d12-releve.sh) :

- écrit en `6e27d509` ;
- retouché après la relecture du conseiller (trois étapes) en `14e0a0be`, puis `223ff315` et `a97b4fbc` à la suite des essais hors réseau ;
- relu par le conseiller après `a97b4fbc`, feu vert sans retouche ;
- lancé à `cee65142`.

**Essais hors réseau, avant le lancement** :

- `cles` : trois `VALIDSIG` sur l'`InRelease` de J1 ; le témoin négatif (copie altérée) donne 0 `VALIDSIG` et un `BADSIG`, car gpgv s'arrête au premier. L'attendu « 3 `BADSIG` » de `223ff315` était faux et a été corrigé en `a97b4fbc`.
- `lecture`, sur cinq jeux fictifs : le critère donne les lignes 1 à 4, et « non établi » sans rétroportages.
- **Écart** : le premier essai de `cles` (`14e0a0be`) a écrit un `statuts.txt` dans le cache de J1. Ce fichier est effacé, et le défaut corrigé en `223ff315`.

**Passages** :

- `reseau` : de 10:00:36Z à 10:00:37Z, code 0, 13 cas, 0 écart. Journal : [`d12-releve-reseau.log`](d12-releve-reseau.log).
- `lecture` : de 10:00:44Z à 10:00:46Z, code 0. Journal : [`d12-releve-lecture.log`](d12-releve-lecture.log).

| N° | Verdict | Mesure |
|---|---|---|
| R1 | **Tenue** | 8 requêtes, toutes vers `snapshot.debian.org` ; chaque fichier a répondu par un 302 vers `/file/…` sur le même hôte, suivi une fois, puis 200 ; aucune redirection non suivie, aucune erreur de curl |
| R2 | **Tenue** | `InRelease` de bookworm : sha256 égal à celui de J1 (`77737fa4…`) |
| R3 | **Tenue** | Empreintes primaires égales à celles de `j2-reseau.log` ; trois `VALIDSIG` (signatures du 11/07/2026), aucun autre statut |
| R4 | **Tenue** | `main/binary-amd64/Packages.xz` : sha256 `9e0b5aab…` et 8 790 396 octets, égaux à l'`InRelease` |
| R5 | **Tenue** | `bookworm-backports` servi : `Suite: oldstable-backports`, `Date` du 06/12/2026 20:22:09 UTC, `Valid-Until` du 13/12/2026 ; deux `VALIDSIG`, par les deux clés « archive » ; `Packages.xz` de 300 424 octets, sha256 égal à l'`InRelease` |
| R6 | **Tenue** | `main` : `golang-go` 2:1.19~1 dépend de `golang-1.19-go` ; seule branche : 1.19.8-2 |
| R7 | **Tenue** | Rétroportages au 06/12 : `golang-1.21-go` 1.21.13, `golang-1.22-go` 1.22.12, `golang-1.23-go` 1.23.5 ; `golang-go` y pointe vers 1.23 |
| R8 | **Tenue** | **Critère : ligne 1.** La plus haute version lue, 1.23.5, est sous la 1.24 qu'exige `go.mod` |
| R9 | **Tenue** | `nodejs` 18.20.4+dfsg-1~deb12u2 |
| R10 | **Tenue** | `debhelper` 13.11.4 |
| R11 | **Tenue** | 30 des 158 noms du verrou sont absents de `main` (chaîne GCC 14, bibliothèques renommées en `t64`, `libicu76`, `libnode115`, Perl 5.40, etc.) ; 128 sont présents |
| R12 | **Tenue** | 8 lignes identiques en chemin et sha256 (paquets `all` inchangés, et `rpcsvc-proto`) |

Seulement relevés : `apt` 2.6.1 et `gpgv` 2.2.40-1.1+deb12u2.

## Lecture

- **Bookworm n'offre aucun plan de sortie à Go amont**, ni dans `main` (1.19) ni dans ses rétroportages (1.23.5 au plus, le 06/12/2026). Le Go de Debian est exclu par `go.mod` lui-même, avant même la question de `GO-2026-6859`. La variante bookworm compilera donc avec Go amont, comme la 07d.
- Ce constat date de l'`InRelease` des rétroportages, le 06/12/2026 à 20:22:09 UTC. Il ne vaut pas pour la suite, et la poche `-security` n'est pas lue.
- **Le verrou de bookworm est à résoudre à nouveau** : 30 noms manquent et seules 8 lignes sont reprises telles quelles. Le verrou de trixie ne se transpose pas.
- Le paquet garde ses deux `Build-Depends` disponibles : `debhelper-compat (= 13)` est servi par debhelper 13.11.4, et `nodejs` est présent, mais en 18.20.4. **L'effet de cette version de nodejs sur le build n'est pas lu.**
- Les dossiers `~/.cache/supply-chain-poc/16/d12` (68 Mo) et `16/j2/d12-gnupg` sont gardés jusqu'à la fin du dessin des tâches, puis seront effacés.

