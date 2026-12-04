# Brique 16, J3 : relevé de santé avant les verdicts du point 2 (prédictions)

Écrit le 04/12/2026, à partir de 23:10:27Z, après le « continue » du propriétaire, lu comme « préparer à sec la suite ». **Lecture locale seulement** : aucune requête externe, aucune lecture dans Zot, sur une VM ou dans le cluster. La relecture du conseiller a eu lieu **avant l'écriture**. Elle a recadré la question : sans mesure pour deux images sur quatre, « verdicts maintenant » n'était pas une option à offrir.

**J3 ne pose aucun verdict.** Il relève ce que J1 n'a pas lu. Viendront ensuite une grille `verdict-j3.md` (précédents : [14](../../14-snapshots-distro/resultats/verdict-j1.md), 17) et une question par verdict. Le script s'écrit après l'accord nommé des hôtes, et se commite avant le passage.

## Ce que J1 laisse (lu dans [`j1-predictions.md`](j1-predictions.md) et les journaux de J1)

| Image (amorce de A) | Amont | Santé mesurée par J1 | Trou |
|---|---|---|---|
| `debian:bookworm-slim` | `debuerreotype/docker-debian-artifacts` (annotation et `GitRepo`) | Le dépôt des artefacts, sans release ni étiquette ; **0 commit en 90 jours** sur la branche par défaut, alors que le dernier push date du 23/11/2026 ; 3 fusions lues | **`debuerreotype/debuerreotype` n'est pas lu**, alors que l'échéance du doc 04 porte sur lui. Le « 0 commit » n'est pas expliqué |
| `ubuntu:24.04` | `git.launchpad.net/cloud-images/+oci/ubuntu-base` (annotation et `GitRepo`) | Aucune (hors GitHub) | Tout |
| `almalinux:9` | `AlmaLinux/container-images` | Aucune release ni étiquette ; 17 commits en 90 jours, deux auteurs ; **65 des 69 fusions lues par un même compte** ; SECURITY.md absent ; 0 avis ; Scorecard n/d | Le soutien du mainteneur principal n'est pas mesuré. `quay.io/almalinuxorg` ne porte aucune annotation : son amont n'est pas établi |
| `quay.io/centos/centos:stream10` | **Non trouvé** (aucun `library/centos`, aucune annotation `source`) | Aucune | Tout. Le manifeste amd64 gardé par J1 (`~/.cache/supply-chain-poc/16/j1/amd64.json`) ne porte que `base.digest` et `created`, et la config de l'image (`sha256:702e8d07…`) n'a pas été lue |

## L'échéance de debuerreotype

- Le doc 04 (§3, ligne 137) dit : dernière release de debuerreotype 0.17 du 08/12/2025 ; **« Risqué » le 09/12/2026 sans nouvelle release** ; « à relever avant tout usage après cette date ».
- Un projet « Risqué » n'est jamais utilisé, sauf pondération du propriétaire (précédent : dnf 4, doc 04, ligne 220).
- La lecture de G1 dit donc si le verdict de l'amorce bookworm est encore un choix.
- L'option B (amorces en service) n'est pas un repli pour Debian : l'amorce trixie a le même amont.

**Signalé à part, hors du point 2** : l'amorce trixie des 06 et 07d (`amont/library/debian@sha256:7378260c…` dans Zot, copiée par `s1.sh` de la 06 et citée par `construire-builder.signee.yaml` de la 07d) a le même amont. Ce que l'échéance implique pour elle n'est pas lu ni tranché ici.

## Gestes (prévus ; le script les reprendra après l'accord)

1. **G1, `api.github.com`** (par `gh`, sans `GITHUB_TOKEN`, sous le compte GitHub du propriétaire) :
   - `debuerreotype/debuerreotype` : `releases/latest`, étiquettes et date de leur commit, commits depuis le 05/09/2026, fusionneurs des 100 dernières PR (comptes comptés, aucun identifiant écrit dans git), SECURITY.md, avis ;
   - `debuerreotype/docker-debian-artifacts` : liste des branches avec la date de leur dernier commit, pour expliquer le « 0 commit » de J1.
2. **G2, `quay.io`** (curl, HTTPS seul, sans `-L`, jeton anonyme demandé à `quay.io` lui-même) :
   - config de `quay.io/centos/centos:stream10` (amd64, `sha256:702e8d07…`), puis manifeste et config de `quay.io/almalinuxorg/almalinux:9` (amd64) ;
   - on n'en garde que les étiquettes (`Labels`) qui nomment une source, un vendeur ou une URL ;
   - **si quay.io répond 3xx vers un autre hôte** (stockage des blobs), seul le nom de cet hôte est noté, et le geste s'arrête. L'hôte amont trouvé, ou l'hôte de stockage, demandera un **second accord nommé**.
3. **G3, `git.launchpad.net`** (curl, HTTPS seul, sans `-L`) : pages de `cloud-images/+oci/ubuntu-base` (références, puis journal de la branche de noble si elle est nommée). Seuls les comptes sont gardés : nombre de commits depuis le 05/09/2026, nombre d'auteurs, domaines des adresses. Aucun nom ni aucune adresse n'est écrit.

**Hôtes demandés** : `api.github.com`, `quay.io`, `git.launchpad.net`. Aucun autre. Les hôtes joints sont relevés et comparés à cette liste, comme à J2.

## Ce que J3 ne couvre pas (noté « non relevé »)

- **Les distributions elles-mêmes** (ligne 52 du README) : cycle de vie de Debian 12, d'Ubuntu 24.04, d'AlmaLinux 9 et de CentOS Stream 10, processus de sécurité, errata. Précédent : pour Rocky, ces éléments sont entrés dans le verdict des images (doc 04, ligne 137).
- **Les outils propres aux cibles**, s'ils diffèrent de ceux des 05 et 06 (vérificateurs rpm-sequoia, gpgv, apt 2.x ; [README de la 09](../../09-openpgp-signing/README.md), ligne 147).
- **Le choix entre `docker.io/library/almalinux` et `quay.io/almalinuxorg/almalinux`** : un choix distinct du verdict, posé à part.
- **La criticité diffère selon la cible** : sous A, appliquée à la lettre du modèle de la 05, l'image rpm sert aussi de base au bootstrap de mock, et son contenu entre dans le build ; l'image deb n'est qu'une amorce ([`q-base-options.md`](q-base-options.md)).

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| Q1 | La dernière release de `debuerreotype/debuerreotype` est toujours la 0.17 du 08/12/2025 | moyenne |
| Q2 | `debuerreotype/debuerreotype` compte moins de 10 commits depuis le 05/09/2026 | moyenne |
| Q3 | `docker-debian-artifacts` porte des branches autres que la branche par défaut, avec un commit après le 05/09/2026 : le « 0 » de J1 tient à la branche lue | moyenne |
| Q4 | `quay.io` répond 3xx vers un autre hôte pour les blobs de config : les étiquettes ne sont pas lues par J3 | moyenne |
| Q5 | Si elles sont lues, les étiquettes de l'image de CentOS Stream ne nomment aucun dépôt source | basse |
| Q6 | `git.launchpad.net` répond 200 sans redirection pour la page des références d'`ubuntu-base` | moyenne |
| Q7 | Une branche d'`ubuntu-base` nomme noble ou 24.04 et porte au moins un commit depuis le 05/09/2026 | moyenne |
| Q8 | Aucun hôte hors des trois demandés n'est joint | haute |

## Résultats (« Lancer J3, 3 hôtes (Reco.) », 2026-12-04T23:11:23Z ; passage de 23:13:18Z à 23:14:08Z, code 0)

Journal : [`j3-releve-passage1.log`](j3-releve-passage1.log) (nommé `j3-releve.log` jusqu'à la reprise de G2). Script : [`j3-releve.sh`](../j3-releve.sh) (`7b8e876c`, commité avant le passage).

| N° | Verdict | Mesure |
|---|---|---|
| Q1 | **Tenue** | Dernière release de `debuerreotype/debuerreotype` : **0.17, publiée le 2025-12-08T22:14:17Z**. La précédente est la 0.16 du 02/09/2025, et avant elle la 0.15 du 01/07/2022. Les dix étiquettes lues donnent le même ordre |
| Q2 | **Tenue** | 2 commits depuis le 05/09/2026, d'un seul auteur ; dernier commit et dernière fusion le 08/09/2026. **100 des 100 dernières fusions par un même compte**. SECURITY.md absent ou illisible ; 0 avis |
| Q3 | **Tenue** | `docker-debian-artifacts` : 9 branches. Les 8 branches `dist-*` ont leur dernier commit le 2026-11-23T00:00:00Z ; `master`, branche par défaut, le 27/11/2024. Le « 0 commit » de J1 tient à la branche lue. La révision annotée sur `debian:bookworm-slim` (`865e49bb…`) est un commit du 23/11/2026 |
| Q4 | **Tenue pour AlmaLinux ; non mesurée pour CentOS** | `almalinuxorg/almalinux` : index et manifeste amd64 égaux à ceux de J1, sha256 vérifiés ; le blob de config répond **302 vers `cdn01.quay.io`**, non suivie. `centos/centos` : le manifeste gardé par J1 est égal à son digest, mais **le script demandait un digest de config tronqué** (`702e8d07bed650…` au lieu de `702e8d07f7bed650…`, deux caractères perdus à la recopie). Le 404 répond donc à un blob qui n'existe pas : **il ne mesure rien**, et le geste CentOS de G2 n'a pas été fait (rectifié après la relecture du conseiller, voir plus bas) |
| Q5 | **Non évaluable** | Aucune étiquette lue |
| Q6 | **Tenue** | Page des références d'`ubuntu-base` : 200, sans redirection ; 44 branches citées (40 écrites au journal) |
| Q7 | **Tenue** | Branche `noble-24.04` : 14 commits sur la première page, du 30/08/2022 au 02/12/2026, dont 3 depuis le 05/09/2026 ; 5 auteurs distincts sur la page (comptés par analyse du HTML, non nommés) |
| Q8 | **Tenue** | Hôtes joints : `api.github.com`, `git.launchpad.net`, `quay.io`. `cdn01.quay.io` n'est que nommé par la redirection ; il n'est pas joint |

**Limites.**
- **Ubuntu** : le script a lu la première branche qui nomme noble (`noble-24.04`) ; une branche `oci-noble-24.04` existe aussi. Lu ensuite sans réseau dans `library/ubuntu`, gardé par J1 : l'image amd64 de `24.04` vient de l'étiquette `refs/tags/dist-noble-amd64-20261120.1-0816ddea`, commit `0816ddea…`, égal à l'annotation. Le lien entre cette étiquette et la branche lue n'est pas établi.
- **Ubuntu** : les auteurs sont comptés sur une page HTML, sans domaine d'adresse. Le soutien (Canonical) n'est pas mesuré.
- **CentOS Stream** : le geste n'a pas été fait (digest tronqué, voir Q4). L'amont de l'image reste inconnu.
- **AlmaLinux sur quay.io** : les étiquettes sont derrière `cdn01.quay.io`, un hôte non accordé.

**Ce que la mesure dit de l'échéance (lecture, aucun verdict posé).**
- La règle du doc 04 (§1) range en « Risqué » un projet sans release depuis plus de 12 mois.
- La 0.17 date du 08/12/2025. Sans nouvelle release, debuerreotype passe donc en « Risqué » le 09/12/2026, comme le doc 04 l'annonçait (ligne 137).
- La mesure ne dit pas si une release sortira d'ici là. Elle montre un seul auteur et un seul fusionneur, et aucun commit depuis le 08/09/2026.
- `docker-debian-artifacts`, lui, publie toujours : 8 branches au 23/11/2026, mais sans release ni étiquette.
- Ce qui en découle pour l'amorce bookworm de A, et pour l'amorce trixie des 06 et 07d, est une décision du propriétaire. Précédent : la pondération de dnf 4 (doc 04, ligne 220).

## Écarts et relecture (ajoutés après d5fb2964)

- **Faute du script** : le digest de config de CentOS Stream était recopié à la main, et tronqué (Q4). La relecture du conseiller l'a trouvée **après** d5fb2964 ; le script `7b8e876c` n'avait pas été relu avant le passage.
- **Gestes non annoncés**, tous sur `api.github.com` (hôte accordé) : la liste des cinq dernières releases, la date du dernier commit de la branche par défaut et celle de la dernière PR fusionnée de debuerreotype, et la date du commit de la révision annotée sur `debian:bookworm-slim`.
- **Lecture locale ajoutée** : les lignes `GitFetch` et `GitCommit` de `library/ubuntu` (limite Ubuntu ci-dessus).

## Additif : reprise de G2 (prédictions, écrites avant la question)

Le geste CentOS n'a pas été fait, et les étiquettes d'AlmaLinux sont derrière `cdn01.quay.io`. La reprise demande un **accord nommé** pour `quay.io` et `cdn01.quay.io`, et pour ces deux blobs de config seulement.
- Le digest de CentOS sera lu dans `amd64.json`, et sa longueur vérifiée (64 caractères), au lieu d'être recopié.
- Une seule redirection sera suivie, vers `cdn01.quay.io` seulement. L'URL signée de la redirection passera par un fichier de config curl 0600, jamais en argument, et sera effacée à la sortie.
- Le premier journal sera gardé en `j3-releve-passage1.log`.

| N° | Prédiction | Confiance |
|---|---|---|
| R1 | Pour le blob de config de CentOS (digest complet), `quay.io` répond 3xx vers `cdn01.quay.io`. Vers un autre hôte, le geste s'arrête, et le nom de l'hôte est noté | moyenne |
| R2 | `cdn01.quay.io` sert les deux blobs (200), et leur sha256 égale leur digest | haute |
| R3 | Les étiquettes de l'image de CentOS Stream ne nomment aucun dépôt source | basse |
| R4 | Les étiquettes de `quay.io/almalinuxorg/almalinux:9` ne nomment aucun dépôt source | basse |
| R5 | Aucun hôte hors de `quay.io` et `cdn01.quay.io` n'est joint | haute |

### Résultats de la reprise (« Reprendre G2 (Reco.) », 2026-12-04T23:18:41Z ; passage de 23:19:35Z à 23:19:37Z, code 0)

Journal : [`j3-releve-passage2.log`](j3-releve-passage2.log). Script : `00dadd34`, commité avant le passage. Le fichier d'en-tête et celui de l'URL signée sont effacés (0 restant dans le cache, compté après le passage).

| N° | Verdict | Mesure |
|---|---|---|
| R1 | **Tenue** | Config de CentOS Stream (digest lu dans `amd64.json`, 64 caractères) : 302 vers `cdn01.quay.io` |
| R2 | **Tenue** | 200 sur `cdn01.quay.io` pour les deux blobs ; sha256 égal au digest pour chacun |
| R3 | **Tenue** | CentOS Stream 10 : 6 étiquettes. `org.label-schema.name` = « CentOS Stream 10 Base Image », `vendor` = « CentOS », `license` = « GPLv2 », `build-date` = 20261130, `io.buildah.version` = 1.45.2. **Aucune ne nomme un dépôt source** |
| R4 | **Tenue** | `quay.io/almalinuxorg/almalinux:9` : **0 étiquette** ; champ `created` de la config : 2026-11-16T17:58:20Z. Pour `docker.io/library/almalinux:9`, J1 n'a lu que l'annotation `created` (2026-11-16T21:44:12Z), ni la config ni les couches : **champs non comparables ; même contenu ou non : non établi** |
| R5 | **Tenue** | Hôtes joints : `quay.io`, `cdn01.quay.io` |

Q5, non évaluable au premier passage, est tenue par la reprise : les étiquettes de CentOS Stream ne nomment aucun dépôt source.

**Écarts et relecture de la reprise.**
- **Gestes non annoncés**, sur `quay.io` (hôte accordé) : l'accord disait « deux blobs de config seulement ». Le script a aussi demandé deux autorisations anonymes, puis l'index et le manifeste d'AlmaLinux.
- **Relecture** : le script `00dadd34` n'a pas été relu avant le passage. Le conseiller l'a relu après `d8817cea`. Il n'y a trouvé aucune faute de mesure, mais ces écarts et une conclusion trop forte en R4, rectifiée.

**Bilan de J3 pour la grille (lecture, aucun verdict).**
- **Debian 12** : l'image vient de `docker-debian-artifacts`, qui publie ; l'outil qui la produit, debuerreotype, passe en « Risqué » le 09/12/2026 sans nouvelle release.
- **Ubuntu 24.04** : l'image vient d'une étiquette de `ubuntu-base` sur Launchpad, actif ; soutien et domaines non mesurés.
- **AlmaLinux 9** : `AlmaLinux/container-images` relevé par J1 (aucune release, fusions concentrées). L'image de quay.io ne dit rien de son origine.
- **CentOS Stream 10** : l'image se déclare de CentOS, construite par Buildah, sans dépôt source. **Son amont reste inconnu** : aucune santé n'est mesurable par les moyens de J1 et J3.
