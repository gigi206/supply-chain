# Brique 16, J2 : signatures des sources et `noble-updates` à deux dates (prédictions écrites avant la question)

Écrites le 04/12/2026 à partir de 22:43:21Z, sur « Préparer J2 à sec », verbatim : réponse du propriétaire à 2026-12-04T22:39:47Z (heure du message dans le journal de la session, tronquée à la seconde). Cette réponse ne vaut que la **préparation** : ni téléchargement, ni requête externe. Relecture du conseiller faite avant l'écriture.

J2 a deux parts :

- **Part A, locale** : sans réseau, sur les fichiers gardés par J1 et le trousseau d'Ubuntu de l'hôte. Elle tourne après le commit de ces prédictions, sur l'accord implicite donné aux étapes prévues ; elle est annoncée ici.
- **Part B, réseau** : clés publiques, seconds canaux et `noble-updates`. Elle attend un **accord nommé**, avec les hôtes nommés un par un plus bas.

## Ce que J2 ne dit pas

- `gpgv` de l'hôte est un **témoin préalable**. Les cibles vérifieront avec leurs propres outils : `sqv` par apt, rpm-sequoia ([README de la 09](../../09-openpgp-signing/README.md), ligne 147). J2 ne les mesure pas.
- Les `repomd.xml` d'AlmaLinux et de CentOS Stream sont **l'état courant** du 04/12. Leur signature ne dit rien de ce qui sera figé : le point 3 du README reste ouvert.
- `noble-security` reste hors de J2, comme les poches `-updates` et `-security` de Debian 12.

## Lu avant l'écriture (orientation, sans réseau)

**Fichiers gardés par J1**, dans `~/.cache/supply-chain-poc/16/j1/index` (hors git). Le journal de J1 ne porte pas leur sha256 : seul leur horodatage (23:13 heure locale, pendant le passage de J1, de 22:12:49Z à 22:13:24Z) les relie à J1. Leurs sha256 sont relevés maintenant (16 premiers caractères) :

| Fichier | sha256 | Signataires (identifiant long, `gpgv` sur un trousseau vide) |
|---|---|---|
| `debian12-InRelease` | `77737fa4b34f2693…` | `6ED0E7B82643E131`, `78DBA3BC47EF2265`, `F8D2585B8783D481` (algorithme 22, EdDSA) |
| `ubuntu2404-InRelease` | `cdb2f31d809f5897…` | `871920D1991BC93C` |
| `alma9-repomd.xml` (`.asc` : `8aa54372d0f24c85…`) | `cff19b6cf520580c…` | `D36CB86CB86B3716` |
| `centos10-repomd.xml` (`.asc` : `f94d561d86615f81…`) | `e93db78c45a23218…` | `05B555B38483C65D` |

**Ancres déjà archivées** dans le dépôt :

- Banc OBS ([`depots.log`](../../../benchmarks/obs/resultats/depots.log), lignes 3 à 15, 29/10/2026) : clés Debian relevées par **deux canaux** (`ftp-master.debian.org` et `salsa.debian.org`), puis signatures valides :
  - sous-clé `4CB50190207B4758A3F73A796ED0E7B82643E131`, clé principale « archive 12 » `B8B80B5B623EAB6AD8775C45B7C5D7D6350947F8` ;
  - sous-clé `B8E5F13176D2A7A75220028078DBA3BC47EF2265`, clé principale « archive 13 » `04B54C3CDCA79751B16BC6B5225629DF75B188BD`.
- Ces deux sous-clés se terminent par `6ED0E7B82643E131` et `78DBA3BC47EF2265` : ce sont **deux des trois signataires** de l'`InRelease` de bookworm.
- **Le troisième, `F8D2585B8783D481`, n'a aucune ancre dans le dépôt.**
- Ubuntu : le trousseau de l'hôte, `/usr/share/keyrings/ubuntu-archive-keyring.gpg`, paquet `ubuntu-keyring` 2023.11.28.1build1, sha256 `80a36b0a6de2f69f…`. Il vient du système de l'hôte, installé par apt ; ce n'est pas une source indépendante d'Ubuntu.
- AlmaLinux et CentOS Stream : **aucune ancre** dans le dépôt.
- Les clés du banc OBS ne sont plus en cache (`~/.cache/supply-chain-poc/obs/entrees/cles` absent) : seules leurs empreintes restent, dans le journal.

## Règle des ancres

Une empreinte ne vaut que si elle vient d'une autre source que la clé.

- **Debian** : empreintes archivées par le banc OBS pour les deux clés « archive » ; deux canaux pour la clé « release 12 ».
- **AlmaLinux et CentOS Stream** : la clé du miroir, face à celle que porte l'image de conteneur officielle relevée par J1 (digest amd64 épinglé). Ce sont deux infrastructures distinctes, pas deux preuves fortes : les images ne sont pas signées (J1, P5 et P7).
- **Ubuntu** : le trousseau de l'hôte seulement. S'il ne connaît pas le signataire, c'est un résultat, pas un échec.

## Gestes

### Part A (locale)

1. **A1, Ubuntu** : `gpgv` sur `ubuntu2404-InRelease`, avec une **copie** du trousseau de l'hôte comme seul trousseau.
2. **A2, témoin négatif** : la même vérification sur une copie dont une ligne du message signé est altérée.
3. Tout se fait avec `--homedir` et `--keyring` explicites, dans `~/.cache/supply-chain-poc/16/j2`. Le trousseau personnel du propriétaire n'est ni lu ni listé.

### Part B (réseau, accord nommé)

1. **B1, clés Debian** : `archive-key-12.asc`, `archive-key-13.asc` et `release-12.asc` sur `ftp-master.debian.org/keys/` (les deux premiers noms sont ceux du banc OBS ; `release-12.asc` est déduit de `release-13.asc`, non vérifié). Second canal pour la clé « release 12 » : `active-keys/add-bookworm-stable` du dépôt `debian-archive-keyring` sur `salsa.debian.org` (nom déduit de `add-trixie-stable`, non vérifié).
2. **B2, vérification de Debian 12** : `gpgv` sur `debian12-InRelease` avec les trois clés.
3. **B3, AlmaLinux 9** : `RPM-GPG-KEY-AlmaLinux-9` sur `repo.almalinux.org` (chemin connu de la session, non vérifié). Second canal : le même fichier sous `etc/pki/rpm-gpg/` dans `docker.io/library/almalinux:9`, au digest amd64 `1a53e1f4…` de J1. Puis `gpgv` sur le `repomd.xml` gardé.
4. **B4, CentOS Stream 10** : la clé officielle de CentOS sur `www.centos.org/keys/` (nom de fichier connu de la session, non vérifié). Second canal : `etc/pki/rpm-gpg/` dans `quay.io/centos/centos:stream10`, au digest amd64 `7425e78c…` de J1. Puis `gpgv` sur le `repomd.xml` gardé.
5. **B5, `noble-updates` à deux dates** : `InRelease` de `noble-updates` sur `snapshot.ubuntu.com`, à `20240601T000000Z` et à `20261105T000000Z`. Pour chacun : code, champs `Date` et `Valid-Until`, sha256, `gpgv` avec le même trousseau qu'en A1.

**Téléchargements de B** :

- Clés : quelques Ko chacune, sha256 relevé.
- Couches d'image : celle de Stream 10 fait **67 185 386 octets** (cache de J1). Celle d'AlmaLinux **n'est pas relevée** : son manifeste est lu en premier et sa taille journalisée avant le tirage. Les couches sont lues en flux ; seuls les fichiers de `etc/pki/rpm-gpg/` sont gardés.
- Deux `InRelease` de `noble-updates`, de quelques centaines de Ko.
- Tout reste dans `~/.cache/supply-chain-poc/16/j2`, hors git.

## Journal, dans un dépôt public

- Seules les lignes `VALIDSIG`, `NO_PUBKEY`, `ERRSIG` et le **code** de `BADSIG` sont gardées, avec l'identifiant de clé. Les lignes `GOODSIG` et `uid` portent des noms et des adresses de tiers : elles ne sont jamais écrites.
- Les empreintes viennent de `gpg --show-keys --with-colons`, champ `fpr` seulement.
- Masque des adresses appliqué au journal entier, par sécurité.

## Hôtes de B, un par un

| Hôte | Geste | Note |
|---|---|---|
| `ftp-master.debian.org` | B1 | joint par le banc OBS |
| `salsa.debian.org` | B1 | joint par le banc OBS |
| `repo.almalinux.org` | B3 | joint par J1 |
| `www.centos.org` | B4 | nom connu de la session, jamais joint par le PoC |
| `auth.docker.io`, `index.docker.io`, `production.cloudfront.docker.com` | B3 | manifeste et couche d'AlmaLinux ; le troisième est la redirection des blobs relevée à la 15 |
| `quay.io` | B4 | manifeste et couche de Stream 10 |
| hôte de stockage des blobs de `quay.io` | B4 | **nom inconnu** : s'il apparaît, il sera relevé au journal et compté comme **écart annoncé** |
| `snapshot.ubuntu.com` | B5 | joint par J1 |

**Redirections** : `curl` en HTTPS seul, sans `-L` ; une redirection n'est suivie qu'une fois, et seulement vers le même hôte (règle de la 14). `crane` suit les siennes : les hôtes qu'il joint sont relevés par son mode verbeux, réduit aux noms d'hôtes ; tout hôte non nommé ci-dessus y serait un écart. Un hôte qui ne répond pas est noté KO, sans autre essai.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| Q1 | A1 : `VALIDSIG` pour `871920D1991BC93C`. Le trousseau de l'hôte connaît la clé de signature automatique d'Ubuntu (clé de 2018) | haute |
| Q2 | A2 : la copie altérée est refusée (`BADSIG`), code non nul | haute |
| Q3 | B1 : `archive-key-12.asc` et `archive-key-13.asc` ont les empreintes `B8B80B5B…0947F8` et `04B54C3C…B188BD` archivées par le banc OBS | haute |
| Q4 | B1 : la clé « release 12 » a la même empreinte par les deux canaux, et cette empreinte se termine par `F8D2585B8783D481` | moyenne (noms de fichiers déduits) |
| Q5 | B2 : trois `VALIDSIG` sur `debian12-InRelease`, dont deux par les sous-clés archivées | haute si Q3 et Q4 tiennent |
| Q6 | B3 : la clé d'AlmaLinux 9 est la même par les deux canaux, son empreinte se termine par `D36CB86CB86B3716`, et le `repomd.xml` gardé est valide | moyenne (chemins non vérifiés) |
| Q7 | B4 : de même pour CentOS Stream 10, avec `05B555B38483C65D` | moyenne (nom de fichier non vérifié) |
| Q8 | B5 : les deux `InRelease` de `noble-updates` sont valides avec le trousseau de A1. Le champ `Date` de chacun est antérieur ou égal à l'horodatage demandé, et les deux diffèrent : l'instantané d'Ubuntu honore l'horodatage pour les poches mobiles | moyenne |
| Q9 | B5 : `Valid-Until` relevé, sans prédiction | — |
| Q10 | Aucun hôte hors de la liste, sauf l'hôte de stockage de `quay.io`, écart annoncé | moyenne |

## Ce qui reste ouvert après J2

- La vérification par les outils des cibles (`sqv`, rpm-sequoia).
- Les poches de sécurité, et ce qui se fige pour AlmaLinux et CentOS Stream (point 3).
- Les verdicts du doc 04 (point 2), et la question « image de base épinglée ou base reconstruite » (doc 04, ligne 223).

## Résultats de la part A (passage du 04/12/2026, 22:44:38Z, code 0)

Script [`j2-locale.sh`](../j2-locale.sh), commité avant le passage (`7d191efd`) ; journal : [`j2-locale.log`](j2-locale.log).

| N° | Verdict | Mesure |
|---|---|---|
| Q1 | **Tenue** | `VALIDSIG F6ECB3762474EDA9D21B7022871920D1991BC93C`, du 25/04/2024, code 0. Le trousseau de l'hôte porte trois clés principales, dont celle-ci |
| Q2 | **Tenue** | Une ligne changée (`Date`) : `BADSIG 871920D1991BC93C`, code 1 |

Ce que cela établit : l'`InRelease` de noble gardé par J1 est signé par une clé que le trousseau de l'hôte connaît, et `gpgv` refuse une copie altérée. L'ancre reste le paquet `ubuntu-keyring` de l'hôte, pas une source indépendante. La part B n'est pas lancée.

## Additif du 04/12/2026, 22:47:00Z : variantes de la part B (avant la question)

Écrit après une seconde relecture du conseiller, avant la question. Les prédictions déjà commitées ne sont pas réécrites ; cet additif les précise.

**Lien des fichiers gardés avec J1, établi** (corrige « seul leur horodatage les relie ») : le sha1 de `debian12-InRelease` vaut `736a99b8b096598d48c438eb356bd074fecfbf23`, le chemin `/file/736a99b8…` relevé par J1 ([`j1-sources.log`](j1-sources.log), ligne 3). Les tailles des quatre fichiers sont celles du journal de J1 : 151 075, 255 850, 3 883 et 2 145 octets.

**Hôte de stockage de `quay.io`** : il n'apparaît dans aucun journal archivé des briques 14, 15 et 17 (seuls `quay.io` et `quay.ceph.io`). Il ne peut donc pas être nommé : **la couche de Stream 10 sort de J2**, dans toutes les variantes. Le second canal de CentOS Stream est laissé à une question ultérieure.

### Variante réduite

Clés, vérifications et `noble-updates`, sans couche d'image. Cinq hôtes : `ftp-master.debian.org`, `salsa.debian.org`, `repo.almalinux.org`, `www.centos.org`, `snapshot.ubuntu.com`. Quelques fichiers de clés (quelques Ko chacun) et deux `InRelease`, soit quelques centaines de Ko au plus.

| N° | Prédiction précisée | Confiance |
|---|---|---|
| Q6r | La clé d'AlmaLinux 9 vient d'**une seule source**, le même hôte que le `repomd.xml` : son empreinte se termine par `D36CB86CB86B3716` et le `repomd.xml` gardé est valide. **Limite écrite** : sans second canal, la clé ne prouve que la cohérence de cet hôte avec lui-même | moyenne |
| Q7r | De même pour CentOS Stream 10, clé de `www.centos.org` seule, `05B555B38483C65D`, avec la même limite | moyenne |
| Q10r | Aucun hôte hors des cinq, sans exception | haute |

Q1 à Q5, Q8 et Q9 restent tels quels.

### Variante avec la couche d'AlmaLinux

La variante réduite, plus le second canal d'AlmaLinux (geste B3) par `docker.io/library/almalinux:9`, **au digest amd64 de J1** (`1a53e1f4…`), jamais par l'étiquette.

- Hôtes en plus : `auth.docker.io`, `index.docker.io`, `production.cloudfront.docker.com`, soit huit en tout.
- Le manifeste est lu d'abord, la taille de la couche journalisée. **Arrêt sans tirage si elle dépasse 100 Mo** (100 000 000 octets).
- Le sha256 de la couche tirée est comparé à son digest. Seuls les fichiers de `etc/pki/rpm-gpg/` sont gardés.
- Q6 s'applique tel qu'écrit ; Q7r et Q10r aussi (sans exception pour `quay.io`).

### Ce que l'accord ne couvrira pas, dans les deux variantes

Ni `gh`, ni VM, ni pod, ni Zot, ni signature, ni installation, ni la couche de Stream 10.

## Résultats de la part B, variante réduite (passage du 04/12/2026, de 22:53:09Z à 22:53:11Z, code 0)

Accord : « Réduite (Recommandé) », réponse du propriétaire à 2026-12-04T22:51:56Z (heure du message dans le journal de la session, tronquée à la seconde), à la question qui nommait les cinq hôtes ; recommandation relue par le conseiller. Script [`j2-reseau.sh`](../j2-reseau.sh), commité avant le passage (`78ae1333`) ; journal : [`j2-reseau.log`](j2-reseau.log).

| N° | Verdict | Mesure |
|---|---|---|
| Q3 | **Tenue** | `archive-key-12.asc` : `B8B80B5B…0947F8`, sous-clé `4CB50190…2643E131` ; `archive-key-13.asc` : `04B54C3C…B188BD`, sous-clé `B8E5F131…47EF2265`. Égales aux empreintes du banc OBS |
| Q4 | **Tenue** | `release-12.asc` (ftp-master) et `add-bookworm-stable` (salsa) : même clé principale `4D64FEC119C2029067D6E791F8D2585B8783D481`, qui se termine bien par `F8D2585B8783D481`. Les deux noms déduits existaient (200) |
| Q5 | **Tenue** | Trois `VALIDSIG` sur `debian12-InRelease`, signatures du 11/07/2026 ; code 0 |
| Q6r | **Tenue** | Clé d'AlmaLinux 9 : `BF18AC2876178908D6E71267D36CB86CB86B3716` ; `repomd.xml` gardé valide (signature du 03/12/2026). **Limite** : une seule source, même hôte que le `repomd.xml` |
| Q7r | **Tenue** | Clé de CentOS : `99DB70FAE1D7CE227FB6488205B555B38483C65D` ; `repomd.xml` gardé valide (signature du 30/11/2026). **Limite** : une seule source |
| Q8 | **Tenue** | `noble-updates` à `20240601T000000Z` : `Date` du 31/05/2024 23:05:48Z ; à `20261105T000000Z` : `Date` du 04/11/2026 22:21:27Z. Chacune antérieure à l'horodatage demandé, les deux différentes ; deux `VALIDSIG` par `…871920D1991BC93C`. L'instantané d'Ubuntu honore l'horodatage pour cette poche mobile, sur ces deux points |
| Q9 | Relevé | **Aucun champ `Valid-Until`** dans les deux `InRelease` de `noble-updates` |
| Q10r | **Tenue** | Hôtes des URL demandées : les cinq accordés. Ce qui tient la liste, c'est l'absence de `-L` et d'aucune réponse 3xx : curl n'a joint aucun autre hôte. Aucune erreur de curl |

**Relevés non prédits** :

- Les deux `InRelease` de `noble-updates` font **la même taille** (126 125 octets) avec des sha256 différents. Ce n'est pas expliqué ; le contenu n'est pas comparé.
- `archive-key-12.asc` et `archive-key-13.asc` font aussi la même taille (11 861 octets), avec des sha256 différents.

**Ce que cela établit** : les quatre sources de la matrice, telles que J1 les a lues, sont signées par les clés relevées.

- **Debian 12** : les trois signataires sont ancrés, deux par les empreintes du banc OBS (deux canaux, 29/10) et le troisième par deux canaux le 04/12. Les deux canaux sont des hôtes du projet Debian ; ce ne sont pas des organisations distinctes.
- **Ubuntu** : ancrée par le trousseau de l'hôte seulement.
- **AlmaLinux et CentOS Stream** : la clé ne vient que d'une source chacune. Elle prouve la cohérence de la source avec elle-même, pas plus. Le second canal (couches d'image) reste à une question ultérieure : la couche de Stream 10 demanderait de nommer l'hôte de stockage de `quay.io`.
- Les fichiers de clés gardés sont dans `~/.cache/supply-chain-poc/16/j2/reseau`, hors git.

Ce qui reste ouvert est listé plus haut (vérificateurs des cibles, poches de sécurité, point 3, verdicts du doc 04).

**Complément non annoncé** (2026-12-04T22:55:58Z, sans réseau, après la relecture du conseiller qui a suivi `746bfb65`) : le journal ne garde pas les mots-clés `EXPKEYSIG`, `REVKEYSIG`, `EXPSIG`, `KEYEXPIRED` et `KEYREVOKED`, qui peuvent accompagner un `VALIDSIG`. `gpgv` a été relancé sur les six fichiers vérifiés (InRelease de bookworm et de noble, deux `repomd.xml`, deux `InRelease` de `noble-updates`), avec les mêmes trousseaux : **0 occurrence** pour chacun. Les verdicts Q1, Q5 à Q8 restent tels quels.
