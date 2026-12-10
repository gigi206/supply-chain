# Brique 16, Ubuntu 24.04 : premier relevé de noble et de l'image d'amorce (prédictions, à sec)

Ce document a été écrit le 10/12/2026, à partir de 20:52:54Z (`date -u`). Il suit le « continue » du propriétaire de 20:49:41Z (journal de la session). Ce « continue » ne vaut que la préparation à sec.

**Rien n'a été lancé** : aucune requête externe, aucun script écrit. Le relevé demande un accord nommé. Le script sera écrit après l'accord, puis commité, relu par le conseiller, recommité, et enfin lancé. Le conseiller a relu l'orientation avant l'écriture.

Ce relevé fait suite au [cadrage](u24-cadrage.md) : réponse « Garder ubuntu:24.04 (A) », section « Suite ». Il prend pour modèle [`d12-releve-predictions.md`](d12-releve-predictions.md).

## Ce que le relevé doit dire

1. **Le Go d'Ubuntu offre-t-il un plan de sortie à Go amont ?** On reprend le critère de bookworm (voir plus bas), lu sur les quatre poches (`noble`, `noble-updates`, `noble-security`, `noble-backports`), dans `main` et dans `universe`. La quatrième poche répond aux rétroportages que lisait le critère de bookworm.
2. **Les composants.** Le filtre de `prefetch-deb` n'admet que `pool/main` et `pool/updates/main` ([`u24-cadrage.md`](u24-cadrage.md)). Pour chaque paquet utile, on note sa poche et son composant.
3. **Les outils de noble, utiles au point ouvert de l'égalité de couche** : versions de `mmdebstrap`, `sbuild`, `libsbuild-perl`, `uidmap`, `iproute2` (les cinq noms d'`inclure` de la pipeline bookworm, [`builder-sbuild.yaml`](../debian12/pipelines/builder-sbuild.yaml), ligne 631), `apt` et `dpkg`. Ces versions sont lues **sans critère**. La comparaison avec la VM de rejeu (mmdebstrap 1.5.7-1+deb13u1, sbuild 0.89.3+deb13u4) est faite par le script, mais elle ne tranche rien : le dessin le fera.
4. **Les paquets du chroot** :
   - `nodejs`, l'autre dépendance de construction (`Build-Depends`) du paquet ;
   - `debhelper`, puisque le paquet exige `debhelper-compat (= 13)` ;
   - les 141 noms de [`chroot-bookworm.txt`](../debian12/chroot-bookworm.txt) : on compte ceux qui sont absents de noble, sans critère.
5. **L'image d'amorce** : quel digest de `docker.io/library/ubuntu:24.04` proposer à l'épinglage. La règle est écrite plus bas. Le **tirage** de l'image n'est **pas** dans cet accord.

## Critère du Go de la distribution, repris de bookworm

Ce critère est lu dans [`d12-releve-predictions.md`](d12-releve-predictions.md) (section « Critère », relue par le conseiller le 07/12). Il est repris en **texte abrégé** : les deux justifications longues du tableau de bookworm (constat de la 07d, décision du 26/11) restent dans ce fichier-là et valent ici.

| Plus haute version de `golang-X.Y-go` lue (quatre poches, `main` et `universe`) | Le Go d'Ubuntu est-il une option ? |
|---|---|
| sous 1.24 | **Non** : `go.mod` l'exclut |
| de 1.24 à 1.26.10 | **Pas sans nouvelle mesure** : le dépôt n'en établit aucune exempte de `GO-2026-6859` |
| 1.26.11 ou un correctif plus récent de la branche 1.26 | **Plan de sortie possible** pour Go amont. Ce n'est pas une option à reposer : la décision de la 07d vaut aussi ici |
| 1.27 ou plus | **Pas sans nouvelle mesure** |

Le relevé ne rouvre pas, dans aucun cas, le choix de Go amont.

## Instantané : la règle, écrite avant la lecture

Sous A, c'est l'image `ubuntu:24.04` qui installe les outils, par apt ou `dpkg -i`, depuis le miroir. Pour la 06, l'amorce est `debian:trixie-20261104-slim` ([README de la 06](../../06-deb-sbuild/README.md), ligne 117), et l'instantané `20261105T000000Z` ([`s6b.sh`](../../06-deb-sbuild/s6b.sh), ligne 110), soit le jour suivant. Aucune règle d'appariement n'est écrite là-bas. Ce précédent est lu par la session : l'instantané est postérieur à l'image.

- **Règle** : un seul horodatage pour les quatre poches, `T = 20261210T000000Z`. C'est une **valeur littérale fixée ici**, même si la réponse arrive un autre jour. L'image proposée devra avoir une annotation `org.opencontainers.image.created` **antérieure ou égale à T**. Ce n'est qu'un indice : le vrai contrôle, des versions installées dans l'image au plus égales à celles de l'index, ne se fera qu'après le tirage (voir les limites).
- **`noble`** est une poche figée depuis le 25/04/2024 (`Date` lue dans le cache de J1). **Contrôle fort** : à T, son `InRelease` doit avoir le sha256 de celui que J1 a tiré à `20261105T000000Z`. Ce sha256 est lu dans le fichier du cache (`~/.cache/supply-chain-poc/16/j1/index/ubuntu2404-InRelease`), jamais recopié : `cdb2f31d…`.
- **`noble-updates`** à T : il n'y a pas de contrôle fort, car l'`InRelease` est neuf. J2 avait lu celui du 05/11 (`Date` du 04/11/2026 à 22:21:27Z). Le nouveau doit avoir une `Date` comprise entre celle-là et T.
- **`noble-security`**, sur `snapshot.ubuntu.com/ubuntu/` : **jamais lu**. Il n'y a pas de contrôle fort, et son absence sur cet hôte est un résultat. `security.ubuntu.com` reste hors de l'accord.
- **`noble-backports`** : **jamais lu**, pas de contrôle fort ; son absence est un résultat. Elle ne sert qu'au critère de Go : le verrou de noble n'y prendra rien sans décision.

## Image : la règle du digest, écrite avant la lecture

- **Digest du verdict** : `docker.io/library/ubuntu:24.04` a été relevé par J1 le 04/12 ([`j1-images.log`](j1-images.log), ligne 24). Son index est `sha256:168a88cc…`, `created` le 2026-11-20. Le script lit ce digest dans le journal, jamais à la main.
- **Règle** :
  - si l'index `168a88cc…` est encore servi par digest, c'est lui qui est proposé ;
  - sinon, on propose l'index que sert aujourd'hui l'étiquette `24.04`, avec son `created` ;
  - dans les deux cas, `created` doit être antérieur ou égal à T.
- **Ce qui est lu** : manifestes seulement, par `crane digest` et `crane manifest`, pour l'index et pour le manifeste amd64. crane vient de mise (`go-containerregistry` 0.20.6).
- **Ce qui n'est pas fait** : ni couche, ni config (ce sont des blobs).
- **Hôtes de crane** : crane tourne en **mode verbeux**, vers un fichier du cache seulement, comme dans J1 ([`j1-releve.sh`](../j1-releve.sh), ligne 34). Mais seules les **lignes de requête** (`--> GET`, `--> HEAD`) en sont extraites, pas toutes les URL : J1 avait compté `github.com` et `hub.docker.com`, lus dans les annotations ([`j1-hotes.log`](j1-hotes.log), écarts). Le journal archivé ne garde que les noms d'hôtes et leurs comptes, passés par le masque `jeton|token`. Le fichier verbeux est gardé jusqu'à la lecture du journal, puis vidé. Pour `ubuntu:24.04` et les autres images, J1 avait relevé `auth.docker.io` et `index.docker.io` comme hôtes de docker.io.
- `cosign tree` n'est pas relancé : il a trouvé 0 entrée le 04/12.

## Gestes prévus (après accord nommé seulement)

**Hôtes** : `snapshot.ubuntu.com`, puis `auth.docker.io` et `index.docker.io` pour crane.

**Fichiers sur `snapshot.ubuntu.com`**, en HTTPS, sous `https://snapshot.ubuntu.com/ubuntu/20261210T000000Z/dists/` :

| Poche | Fichiers | Taille compressée (lue dans le cache) |
|---|---|---|
| `noble` | `InRelease`, `main/binary-amd64/Packages.xz`, `universe/binary-amd64/Packages.xz` | 1 401 160 et 15 037 908 octets (`InRelease` de J1) |
| `noble-updates` | les trois mêmes | de l'ordre de 1,4 et 1,7 Mo au 05/11 (`InRelease` de J2) ; à T, lues dans le nouvel `InRelease` |
| `noble-security` | les trois mêmes, si l'`InRelease` est servi et signé | non lue |
| `noble-backports` | les trois mêmes, si l'`InRelease` est servi et signé | non lue |

Cela fait **douze fichiers au plus**, avec **deux requêtes au plus par fichier**, soit vingt-quatre au total. Les redirections suivent le geste de `lire()` de [`j1-releve.sh`](../j1-releve.sh) (lignes 124 à 141) : pas de `-L`, une redirection au plus, et seulement vers le même hôte. J1 et J2 ont reçu un 200 direct pour les `InRelease` de cet hôte ([`j2-reseau.log`](j2-reseau.log), lignes 40 et 50). Pour les `Packages.xz`, la réponse n'est pas connue.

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
| U1 | Seuls `snapshot.ubuntu.com`, `auth.docker.io` et `index.docker.io` sont joints : curl par ses URL, crane par ses lignes de requête. Aucune redirection ne quitte son hôte. Aucune erreur de curl ni de crane | haute pour curl ; moyenne pour crane (un hôte de redirection de docker.io n'est pas exclu) |
| U2 | L'`InRelease` de `noble` à T a le sha256 de J1 (`cdb2f31d…`) | haute (poche figée) |
| U3 | Le sha256 de la copie du trousseau égale le préfixe de J2. Chaque `InRelease` servi porte un `VALIDSIG` par `…871920D1991BC93C` | haute |
| U4 | L'`InRelease` de `noble-updates` est servi à T. Sa `Date` est postérieure au 04/11/2026 à 22:21:27Z et antérieure à T. Son sha256 diffère de celui du 05/11 | moyenne |
| U5 | L'`InRelease` de `noble-security` est servi par `snapshot.ubuntu.com/ubuntu/` à T et signé par la même clé | moyenne. **S'il est absent, c'est un résultat, pas un échec** |
| U5b | L'`InRelease` de `noble-backports` est servi à T et signé par la même clé | moyenne. Absence : résultat |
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

**Énumération de Go** : le motif retient tous les paquets `golang-go` et `golang-[0-9]*-go` des huit index au plus, avec leur version et leur `Depends`. Ce n'est pas une liste fixe.

## Limites

- Le Go venu de `noble-security` ou de `noble-backports` est vu seulement si ces poches sont servies (U5, U5b).
- **`created` antérieur à T** n'est qu'un indice. Le vrai contrôle (versions des paquets de l'image au plus égales à celles de l'index à T) demande le contenu de l'image, donc son tirage, hors de cet accord.
- **La liste d'amorce de noble** (les `.deb` que l'image installera hors ligne, comme `amorce` pour bookworm) dépend du contenu de l'image : elle n'est pas dans ce relevé.
- L'ancre de la clé reste le paquet `ubuntu-keyring` de l'hôte seul (J2, partie A). Le second canal est hors de l'accord.
- Le relevé ne dit rien de l'égalité de couche. Il donne seulement les versions d'outils que le dessin comparera.
- La taille décompressée totale est **extrapolée** à partir des tailles du 05/11, sans `noble-security` ni `noble-backports`. La taille réelle sera notée.

## Accord du propriétaire, script et banc

- **Accord** : « Lancer le relevé (Reco.) », verbatim. Question posée à 2026-12-10T20:56:13Z, réponse à 20:56:17Z (journal de la session). L'autre choix proposé était « Index seuls ».
- **Script** : [`u24-releve.sh`](../u24-releve.sh), écrit après l'accord (`b9a2e4e1`). Il se découpe en quatre étapes, `cles`, `reseau`, `image` et `lecture`, et une garde `ACCORD` protège les deux étapes qui font des requêtes.
- **Retouches après la relecture du conseiller** (après `b9a2e4e1`) :
  - U4 devient un verdict et n'arrête plus la poche ;
  - `timeout 60` sur crane ;
  - U8 est dite « non établie » s'il manque une poche ;
  - le corps d'une réponse non servie est vidé ;
  - le fichier verbeux de crane n'est vidé que si des lignes de requête y ont été reconnues.
- **Banc hors réseau**, dans la scratchpad, sous `unshare -rn`. Aucun journal n'est archivé, et le dossier est effacé après le banc.
  - **`cles`** : 9 cas, 0 écart. Le trousseau égale le préfixe de J2. On obtient un `VALIDSIG` par `…871920D1991BC93C` sur les `InRelease` de J1 et de J2, et un `BADSIG` sur la copie altérée.
  - **`reseau`**, avec une doublure de curl qui sert l'`InRelease` de J1 pour `noble`, celui de J2 pour `noble-updates`, et un 404 pour le reste :
    - U2 est OK ;
    - U4 est non tenue, sans arrêter la poche ;
    - quatre KO, ceux des `Packages.xz` non servis ;
    - U5 et U5b sont non tenues, sans KO ;
    - 8 requêtes, toutes vers `snapshot.ubuntu.com`.
  - **`image`**, avec une doublure de crane qui sert un index factice ; le digest du verdict n'est pas servi :
    - la branche « étiquette » est prise, avec le descripteur amd64 et le contrôle de `created` ;
    - les hôtes sont `auth.docker.io` et `index.docker.io`, et une ligne d'annotation vers `github.com` n'est pas comptée ;
    - 7 cas, 0 écart.
  - **Non éprouvé** : le chemin nominal des `Packages.xz` (sha256, décompression, marque `integre`) et l'étape `lecture`. Ce sont les mêmes fonctions que `d12-releve.sh`, sauf le composant. `lecture` est hors réseau et rejouable.
  - **Hypothèse non mesurée** : le format des lignes de requête du mode verbeux de crane (`--> GET https://…`). S'il diffère, `image` rend un KO de forme, et le fichier verbeux est gardé pour le diagnostic.

## Résultats du 10/12/2026 (relevé fait en partie)

Les étapes ont été lancées après le commit `1c42e3c1`, toutes avec le même script `6c3d96aa` :

| Étape | Journal | Heures (UTC) | Code |
|---|---|---|---|
| `reseau` | [`u24-releve-reseau.log`](u24-releve-reseau.log) | 21:03:26Z à 21:03:45Z | 1 |
| `image` | [`u24-releve-image.log`](u24-releve-image.log) | 21:03:58Z à 21:04:01Z | 0 |
| `lecture` | [`u24-releve-lecture.log`](u24-releve-lecture.log) | 21:04:06Z à 21:04:10Z | 0 |

**Erreurs serveur de `snapshot.ubuntu.com`.** Ce ne sont pas des écarts de contenu : aucun fichier servi n'a été refusé. Trois écarts sont comptés, tous dus à des fichiers non servis :

- `noble-updates` : l'`InRelease` répond 502. La poche n'est pas lue.
- `noble-security` : l'`InRelease` est servi (200), signé par `…871920D1991BC93C`, avec une `Date` du 09/12/2026 à 22:03:56Z. Mais ses `Packages.xz` répondent 502 (`main`) et 500 (`universe`).
- `noble-backports` : l'`InRelease` répond 500.

Il y a eu 8 requêtes sur les 24 de l'accord, toutes vers `snapshot.ubuntu.com`, sans aucune redirection. La cause des 5xx n'est pas établie : un incident passager, une charge du service ou un horodatage trop récent sont possibles, mais rien ne permet de trancher. Les 16 requêtes qui restent dans l'accord n'ont pas été dépensées. Le script refuse de relancer `reseau` sur un dossier existant ; une reprise demande une décision.

| N° | Résultat |
|---|---|
| U1 | **Tenue**. curl n'a joint que `snapshot.ubuntu.com` (8 requêtes). Les lignes de requête de crane ne nomment que `auth.docker.io` (4) et `index.docker.io` (8). Aucune erreur de curl. |
| U2 | **Tenue**. L'`InRelease` de `noble` à T a le sha256 de J1, `cdb2f31d…`. |
| U3 | **Tenue** sur les deux `InRelease` servis (`noble`, `noble-security`) : un `VALIDSIG` par `F6ECB376…871920D1991BC93C` chacun. Le trousseau égale le préfixe de J2. |
| U4 | **Non établie** : l'`InRelease` de `noble-updates` n'a pas été servi (502). |
| U5 | **Tenue**, au sens strict de la prédiction : l'`InRelease` est servi à T et signé par la même clé. Le « non tenue (servi, non conforme) » du journal est un mot du script : rien n'a été refusé. Les index non servis relèvent d'U6, qui est **non établie** pour cette poche. |
| U5b | **Non établie** : un 500 ne dit pas que la poche est absente. Seul un 404 aurait été le résultat prévu. |
| U6 | **Tenue** pour les deux `Packages.xz` de `noble` (`main` : 1 401 160 octets ; `universe` : 15 037 908), sha256 et tailles égaux à l'`InRelease`. Une fois décompressés : 7 165 069 et 73 379 142 octets. |
| U7 | **Tenue** : aucun `Valid-Until` dans les deux `InRelease` lus. |
| U8 | **Non établie** : seule la poche `noble` a été lue. Sur `noble` seule, on est en **ligne 1** : `golang-go` dépend de `golang-1.22-go` 1.22.2-2, et `universe` porte `golang-1.21-go` 1.21.9-1. |
| U9 | **Tenue** : `nodejs` 18.19.1+dfsg-6ubuntu5, dans **`universe`**. |
| U10 | **Tenue** : `debhelper` 13.14.1ubuntu5. |
| U11 | **Tenue sur `noble` seule** (`noble-updates` n'est pas lue) : les cinq noms sont présents. **mmdebstrap 1.4.3-6** (`universe`), contre 1.5.7 dans la VM de rejeu ; sbuild et libsbuild-perl 0.85.7 ; uidmap 1:4.13+dfsg1-4ubuntu3 ; iproute2 6.1.0-1ubuntu6. |
| U12 | Relevé : apt 2.7.14build2, dpkg 1.22.6ubuntu6 (poche `noble`). |
| U13 | **Tenue sur `noble` seule** : 13 des 141 noms de `chroot-bookworm.txt` sont absents de noble. Ce sont des bibliothèques versionnées, plus `usrmerge`. |
| U14 | **Non tenue** : l'index `168a88cc…` est encore servi par digest, et intègre. Mais l'étiquette `24.04` sert **le même** index, et non un autre. |
| U15 | **Tenue** : l'index proposé est `sha256:168a88cc…`. Son manifeste amd64 est `sha256:b7521181…` (sha256 vérifié, 1 couche nommée, non tirée), avec `created` le 2026-11-20 et la révision `0816ddea…`. |

**Ce qui est établi pour le dessin**, à partir de la poche `noble` seulement :

- **nodejs est dans `universe`.** Le filtre `pool/main|pool/updates/main` de `prefetch-deb` devra s'ouvrir à `universe`, et le miroir du chroot devra porter ce composant. C'est une forme de tâche neuve.
- **Avec mmdebstrap 1.4.3 dans noble** contre 1.5.7 dans la VM, la plateforme (sous A) et le domaine auraient deux versions amont différentes. Le point ouvert de l'égalité de couche est donc **confirmé** sur les versions. Son effet sur la couche n'est pas mesuré.
- **La poche de sécurité est sur le même arbre que `noble`** (`snapshot.ubuntu.com/ubuntu/`) : son `InRelease` y est servi et signé. Le cadrage la classait parmi les « non lus ».
- **Go de la release** : 1.22.2, sous la 1.24 qu'exige `go.mod`. Ce qu'apportent `noble-updates`, `noble-security` et `noble-backports` reste **non lu**.
- **Index à épingler** : `168a88cc…`, encore servi le 10/12. Le tirage reste sous un accord à part.

**Corps des réponses 5xx** : ceux des deux `InRelease` (108 et 186 octets) ont été vidés par le script et sont perdus. Ceux des deux index de `noble-security` sont restés dans le cache. Ils ont été lus sans réseau le 10/12 et ne vont pas dans git : ce sont des pages d'erreur génériques, « 502 Bad Gateway » (108 octets) et « 500 Internal Server Error » de nginx (186 octets). Rien n'y lie l'erreur à l'horodatage.

**Gardés** : `~/.cache/supply-chain-poc/16/u24`, qui contient les index de `noble` et l'`InRelease` de `noble-security`, ainsi que `~/.cache/supply-chain-poc/16/j2/u24-gnupg`. Ils servent jusqu'au verrou de noble. Le fichier verbeux de crane a été vidé par `lecture`, après la reconnaissance de ses lignes de requête.

## Reprise proposée (à sec, avant la question)

L'accord du relevé ne nommait pas de reprise. Les précédents la demandent ou la nomment (« Relancer, 2 reprises », « reprises comprises »). Elle fait donc l'objet d'une question.

- **Périmètre** : le même hôte, `snapshot.ubuntu.com`, et le même horodatage `T = 20261210T000000Z`, inchangé. Huit fichiers au plus :
  1. l'`InRelease` de `noble-updates`, en premier : c'est cette requête qui teste l'hypothèse d'un incident passager ;
  2. les deux index de `noble-updates` (`main`, `universe`) ;
  3. les deux index de `noble-security`. Ils sont lus d'après l'`InRelease` gardé, qui est revérifié hors réseau avant (signature et sha256 `b5e9600a…`, lu dans le journal) ;
  4. l'`InRelease` de `noble-backports`, puis ses deux index.
- **Budget** : seize requêtes au plus, ce qui reste des vingt-quatre. Le compte est **cumulé** avec les huit déjà faites : `hotes.txt` n'est pas remis à zéro, et le total ne dépassera pas vingt-quatre.
- **Arrêt** : la reprise s'arrête au premier 5xx, et tout ce qui suit reste non lu. Un 404 est un résultat ; un 5xx laisse la prédiction « non établie ».
- **Corps des réponses autres que 200** : ils sont gardés dans le cache (`<fichier>.corps-<code>`), jamais dans git, et leur taille est notée.
- **Journaux** : `u24-releve-reprise.log`, neuf. Avant de rejouer `lecture`, son journal actuel sera renommé `u24-releve-lecture-passage1.log`.
- **Hors de la reprise** : aucune requête vers docker.io ; rien d'autre que ce qui est dit pour le relevé.
- **Si un 5xx revient** : T devient suspect. Ce sera une autre question, avec un horodatage T' littéral écrit avant la lecture et postérieur au 20/11 (`created` de l'image). T' n'est pas choisi ici.

**Prédictions de la reprise**

| N° | Prédiction | Confiance |
|---|---|---|
| UR1 | L'`InRelease` de `noble-updates` est servi (200) : les 5xx étaient passagers | basse : aucune mesure locale ne départage |
| UR2 | Si UR1 tient : U4, U6 et U5b se jugent comme prévu, et U8 devient établie (ligne 1 ou 2) | moyenne |
| UR3 | Seize requêtes au plus, vingt-quatre au plus en cumul, toutes vers `snapshot.ubuntu.com` | haute |

## Reprise : accord, script et bancs

- **Accord** : « Reprendre à T (Reco.) », verbatim. Question à 2026-12-10T21:08:00Z, réponse à 21:08:10Z (journal de la session). L'autre choix proposé était « Dessin d'abord ».
- **Script** : étape `reprise` de [`u24-releve.sh`](../u24-releve.sh), écrite en `9e5e70cc`, puis retouchée en `de94ba5c` et `fbe2b6c6`.
- **Retouches après la relecture du conseiller** (après `de94ba5c`) :
  - arrêt aussi sur un code 000 ;
  - les corps 5xx des index de `noble-security` sont mis de côté (`.corps-releve`) avant toute requête.
- **Bancs hors réseau** (scratchpad, `unshare -rn`, doublure de curl, aucun journal archivé, dossier effacé) :
  1. **502 au premier fichier** : arrêt, 1 requête (9 en cumul), U4 et U5b non établies, corps gardé. Le code 0 de ce banc a fait ajouter la ligne `ARRÊT`.
  2. **200 sur l'`InRelease` de J2, puis 404** : 6 requêtes (14 en cumul), U4 non tenue sans arrêt, U5b non tenue en résultat (404). Ce banc a fait juger UR3 sur les hôtes et le cumul seuls.
  3. **Échec de curl (000)** : arrêt après une requête, mise de côté d'un corps du relevé, code 1.

## Résultats de la reprise et lecture complète (10/12/2026)

| Étape | Journal | Heures (UTC) | Code |
|---|---|---|---|
| `reprise` | [`u24-releve-reprise.log`](u24-releve-reprise.log) | 21:11:43Z à 21:13:36Z | 0 (22 cas, 0 écart) |
| `lecture` (passage 2) | [`u24-releve-lecture.log`](u24-releve-lecture.log) | 21:13:41Z à 21:13:47Z | 0 |

Le premier passage de `lecture` est renommé [`u24-releve-lecture-passage1.log`](u24-releve-lecture-passage1.log).

**Les 5xx étaient passagers.** Les huit fichiers de la reprise sont servis en 200, sans arrêt, en 8 requêtes, toutes vers `snapshot.ubuntu.com`, soit **16 en cumul** sur les 24 accordées.

Les deux corps 5xx du relevé sont gardés dans le cache, sous `Packages.xz.corps-releve`. Ils restent hors de git.

| N° | Résultat après la reprise |
|---|---|
| UR1 | **Tenue** : l'`InRelease` de `noble-updates` est servi (200). |
| UR2 | **Tenue** : U4, U5b et U6 se jugent comme prévu, et U8 est établie. |
| UR3 | **Tenue** : 8 requêtes pour la reprise, 16 en cumul, un seul hôte. |
| U3 | **Tenue sur les quatre poches** : les `InRelease` de `noble-updates` et de `noble-backports` portent eux aussi un `VALIDSIG` par `…871920D1991BC93C`, et aucun autre statut. |
| U4 | **Tenue** : `Date` du 09/12/2026 à 20:49:23Z, sha256 `8f496e64…`, différent de celui du 05/11. |
| U5b | **Tenue** : l'`InRelease` de `noble-backports` est servi et signé (`Date` du 09/12/2026 à 19:32:39Z). |
| U6 | **Tenue** pour les huit index : sha256 et tailles égaux à leurs `InRelease`. |
| U7 | **Tenue sur les quatre poches**. Le décompte de `noble-updates` et de `noble-backports` est fait à part, le 10/12 à 21:14:12Z, sans réseau, par `grep -c '^Valid-Until:'` sur les `InRelease` du cache : 0 dans chacun des quatre. L'étape `reprise` ne fait pas ce décompte. |
| U8 | **Tenue**, **ligne 2** du critère. `universe` de `noble-updates` et de `noble-security` porte `golang-1.23-go` 1.23.1, `golang-1.24-go` 1.24.13, `golang-1.25-go` 1.25.14 et `golang-1.26-go` **1.26.8**. Aucune n'atteint 1.26.11, et aucune n'est établie exempte de `GO-2026-6859` dans le dépôt. `golang-go` dépend toujours de 1.22. noble n'offre donc pas de plan de sortie à Go amont sans nouvelle mesure. |
| U11 | **Tenue sur les quatre poches** : mmdebstrap **1.4.3-6** seulement (`noble/universe`). sbuild et libsbuild-perl sont en 0.85.7 (`noble`), 0.85.10ubuntu0.3 (`-updates`) et 0.88.3ubuntu2~bpo24.04.1 (`-backports`). uidmap et iproute2 ont aussi leur version de `-updates`. |
| U12 | Relevé : apt 2.8.4ubuntu0.1 et dpkg 1.22.6ubuntu6.6 dans `-updates` et `-security`. |
| U13 | **Tenue sur les quatre poches** : les 13 mêmes noms sont absents. |

**Ce qui est établi pour le dessin** :
- **nodejs** n'existe qu'en 18.19.1, dans `noble/universe`, sans mise à jour dans les trois autres poches. Le filtre `pool/main|pool/updates/main` de `prefetch-deb` devra s'ouvrir à `universe`.
- **mmdebstrap** n'existe qu'en 1.4.3 dans noble, sur toutes les poches, contre 1.5.7 dans la VM de rejeu. Sous A, l'égalité de couche reste un point ouvert, avec deux versions amont différentes.
- **Go** : on garde Go amont, comme pour bookworm.
- **Index de l'image** : `168a88cc…`, à épingler sous l'accord de tirage.
- **À porter à la question de santé, sans conclure** : nodejs n'existe que dans la version de la poche de sortie, sans mise à jour dans les trois autres poches. Le doc 04 porte déjà un verdict « À surveiller, chemin critique » pour nodejs 18, celui de bookworm (lignes 153 et 227, d'après `docs/03`) ; son application à celui de noble n'est pas lue.

**Écarts de conduite** :
- deux bancs ont tourné sur une version **non commitée** du script, tous deux hors réseau sous `unshare -rn` : celui de `reseau` et `image` (HEAD `b9a2e4e1`, script `6c3d96aa`, commité ensuite en `1c42e3c1`), et le second banc de la reprise (avant `de94ba5c`). Les lancements réels ont tous tourné sur une version commitée ;
- l'étape `image` a été lancée au premier plan, alors que ses délais cumulés dépassaient 2 min. Elle a duré 3 s.

## Relectures

- Le conseiller a relu l'orientation avant l'écriture, puis le texte après `fac6f916`, puis le script après `b9a2e4e1` (les retouches de `1c42e3c1` n'ont pas été relues), puis les résultats après `f010be0a` (corrections d'U5, U5b, U11, U13 et de la poche de sécurité, non relues), puis l'étape `reprise` après `de94ba5c` (les retouches de `fbe2b6c6`, arrêt sur 000 et mise de côté des corps, ne sont pas relues), puis les résultats de la reprise après `ab4f5f14` (lignes U3 et santé, écarts, phrase de `docs/03` : non relues).
- Retouches faites ensuite, **non relues** :
  - crane en mode verbeux, lignes de requête seules ;
  - `noble-backports` ajoutée (douze fichiers, vingt-quatre requêtes) ;
  - instantané de la 06 sourcé par `s6b.sh` (ligne 110) ;
  - critère de Go marqué « abrégé » ;
  - T écrit comme valeur littérale ;
  - deux limites ajoutées (`created` comme indice, liste d'amorce hors relevé).
