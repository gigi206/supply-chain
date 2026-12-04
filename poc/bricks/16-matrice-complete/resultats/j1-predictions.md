# Brique 16, J1 : relevé à distance (prédictions écrites avant la question)

Écrites le 04/12/2026 à partir de 2026-12-04T22:07:49Z, avant toute question sur J1 et avant son script. Rien n'est accordé ni lancé. Le script (`j1-releve.sh`) sera écrit après l'accord et commité avant le passage. Il reprendra `releve_depot` de la [14](../../14-snapshots-distro/sante.sh), la seule fonction `image()` de la [05](../../05-rpm-mock/sante.sh) **sans sa lecture de configuration** (`crane config` lit un blob ; le reste de l'étape `signatures` de la 05 joint des hôtes hors de la liste ci-dessous et n'est pas repris), et [`scorecard.sh`](../../../../tools/health/scorecard.sh).

Relecture du conseiller faite avant le commit de ce fichier ; corrections appliquées (redirections, `image()`, hôtes cités, trou de CentOS Stream).

## Portée

Lecture seule, depuis l'hôte : aucune installation, aucune VM, aucun pod, aucun paquet, aucune couche d'image. Ce qui est lu : des réponses d'API, des manifestes d'images et des fichiers d'index de dépôts (`InRelease`, `repomd.xml` et leur signature). Ces fichiers sont gardés dans `~/.cache/supply-chain-poc/16/j1`, hors de git.

EL8 est hors de J1, car le point 6 n'est pas tranché. Aucun verdict n'est inscrit au doc 04 par J1 : les verdicts reviennent au propriétaire après le relevé.

## Gestes

1. **Amont des images officielles** : par `gh api` (sans `GITHUB_TOKEN`), lecture de `library/debian`, `library/ubuntu` et `library/almalinux` dans `docker-library/official-images`. On n'en garde que les lignes `GitRepo` et le nombre de mainteneurs déclarés. Leurs noms et adresses restent hors du journal : ce sont des tiers. En revanche, `releve_depot` écrit, comme à la 14, des identifiants GitHub publics, des domaines d'adresses (jamais d'adresse) et les résumés des avis publiés.
2. **Santé** : `releve_depot` et Scorecard sur chaque dépôt GitHub trouvé au geste 1. Un amont hors GitHub est seulement noté, sans requête vers son hôte.
3. **Images** (manifestes seulement, par `crane` et `cosign tree`) : `docker.io/library/debian:bookworm-slim`, `docker.io/library/ubuntu:24.04`, `docker.io/library/almalinux:9`, `quay.io/almalinuxorg/almalinux:9` et `quay.io/centos/centos:stream10`. On relève :
   - le digest de l'étiquette au moment du relevé, sans épinglage ;
   - les plateformes ;
   - les manifestes d'attestation et leurs types ;
   - les entrées de `cosign tree` ;
   - les annotations de l'index et du manifeste amd64 (`org.opencontainers.image.source`, `.revision`, `.created`), qui peuvent nommer l'amont quand le geste 1 n'y arrive pas (CentOS Stream, AlmaLinux sur quay.io). Aucun blob n'est lu.

   Les deux références de quay.io ne sont pas vérifiées : `quay.io/centos/centos:stream10` est cité par la [14](../../14-snapshots-distro/README.md), ligne 295 (image de base de Pulp) ; `quay.io/almalinuxorg/almalinux:9` est un nom connu de la session seulement.
4. **Sources** (forme seulement, sans vérifier de signature) :
   - **Debian 12** : `InRelease` de bookworm sur `snapshot.debian.org`, à l'horodatage `20261105T000000Z` déjà employé par la 06 (`s4b.sh`, ligne 38) ;
   - **Ubuntu 24.04** : `InRelease` daté de noble sur `snapshot.ubuntu.com` ;
   - **AlmaLinux 9** : `repomd.xml` et `repomd.xml.asc` de BaseOS sur `repo.almalinux.org`, et la liste des versions mineures gardées sur `vault.almalinux.org` ;
   - **CentOS Stream 10** : `repomd.xml` et `.asc` de BaseOS sur `mirror.stream.centos.org`, et la liste des composes datés sur `composes.stream.centos.org`.

   Pour chacun, on relève : le code HTTP, les champs `Date` et `Valid-Until`, la présence d'une signature, et la profondeur de conservation lisible dans les listes. La vérification des signatures (trousseaux, empreintes publiées) est laissée à J2 : le trousseau de Debian est absent de l'hôte, celui d'Ubuntu est présent.

## Hôtes, un par un

| Hôte | Geste | Note |
|---|---|---|
| `api.github.com` | 1, 2 | `gh`, sous le compte GitHub du propriétaire (identifiants de gh) |
| `api.securityscorecards.dev` | 2 | `scorecard.sh` |
| `auth.docker.io`, `index.docker.io` | 3 | joints par cosign à la 15 (relevé de kv) |
| `production.cloudfront.docker.com` | 3 | redirection des blobs de Docker Hub, relevée à la 15 ; nommé au cas où, aucun blob n'est demandé |
| `quay.io` | 3 | manifestes seulement |
| `tuf-repo-cdn.sigstore.dev` | 3 | racine TUF de cosign, si son cache ne suffit pas |
| `snapshot.debian.org` | 4 | déjà joint par la 06 |
| `snapshot.ubuntu.com` | 4 | cité au [doc 00](../../../../docs/00-etude-existant.md), ligne 249 ; jamais joint |
| `repo.almalinux.org`, `vault.almalinux.org` | 4 | noms connus de la session, non vérifiés |
| `mirror.stream.centos.org`, `composes.stream.centos.org` | 4 | noms connus de la session, non vérifiés |

**Redirections.** Pour `curl` (geste 4) : HTTPS seul, sans `-L` ; une redirection n'est suivie qu'une fois, et seulement vers le même hôte (règle de la 14, README, ligne 430). Une autre réponse 3xx est notée avec le seul nom de l'hôte visé, sans le joindre. `gh`, `crane` et `cosign` suivent leurs redirections eux-mêmes : les hôtes qu'ils joignent sont relevés au journal (mode verbeux de cosign, comme à la 15), et tout hôte non nommé ci-dessus y serait un **écart** déclaré. Un hôte qui ne répond pas est noté KO, sans autre essai.

**Trou annoncé.** Si P4 tient et qu'aucune annotation ne nomme l'amont, J1 ne relève aucune santé pour CentOS Stream (ni dépôt, ni Scorecard) : seulement son image et ses sources.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| P1 | `library/debian` renvoie à `debuerreotype/docker-debian-artifacts`, comme pour trixie (doc 04, ligne 195) | haute |
| P2 | `library/ubuntu` renvoie à un dépôt hors GitHub (Launchpad) : pas de Scorecard | moyenne |
| P3 | `library/almalinux` renvoie à un dépôt GitHub de l'organisation AlmaLinux | moyenne |
| P4 | Aucun fichier `library/centos` en service : l'amont de `quay.io/centos/centos:stream10` n'est pas lisible par le geste 1 | moyenne |
| P5 | `cosign tree` ne trouve aucune signature sur les trois images de `docker.io/library`, comme pour Debian au doc 04 | haute |
| P6 | Les images de `docker.io/library` portent des manifestes d'attestation non signés | haute |
| P7 | `quay.io/centos/centos:stream10` : aucune signature trouvée par `cosign tree` | moyenne |
| P8 | `snapshot.debian.org` sert un `InRelease` daté pour bookworm | haute |
| P9 | `snapshot.ubuntu.com` sert un `InRelease` daté pour noble | moyenne |
| P10 | `repo.almalinux.org` ne sert que la dernière version mineure de la 9 ; les précédentes sont sur `vault.almalinux.org` ; `repomd.xml.asc` est présent | moyenne |
| P11 | `mirror.stream.centos.org` ne garde que l'état courant de Stream 10 ; `composes.stream.centos.org` liste des composes datés, de conservation limitée | faible |
| P12 | Aucun dépôt GitHub trouvé ne remplit le critère « Risqué » du doc 04 (archivé, ou aucune release depuis 12 mois) | moyenne |

## Ce qui reste ouvert après J1

Les points 1 à 9 du README. Les verdicts du doc 04 se décideront avec le propriétaire, sur le relevé. La vérification des signatures des sources est pour J2.

## Résultats (« Lancer J1 (Recommandé) », 2026-12-04T22:10:31Z ; passage de 22:12:49Z à 22:13:24Z, code 0)

Journaux : [`amont`](j1-amont.log), [`images`](j1-images.log), [`sante`](j1-sante.log), [`sources`](j1-sources.log), [`hotes`](j1-hotes.log), par [`j1-releve.sh`](../j1-releve.sh), commité avant le passage (`337ce5dd`). Un premier lancement n'a pas démarré : la redirection de sa sortie visait `~/.cache/supply-chain-poc/16`, qui n'existait pas. Le shell a échoué avant le script, sans aucune requête ni journal. Le dossier a été créé, puis le script relancé à l'identique.

| N° | Tenue ? | Mesure |
|---|---|---|
| P1 | **Tenue** | `library/debian` : `GitRepo` unique `debuerreotype/docker-debian-artifacts` ; 2 mainteneurs déclarés |
| P2 | **Tenue** | `library/ubuntu` : `git.launchpad.net/cloud-images/+oci/ubuntu-base`, hors GitHub : ni Scorecard ni relevé de dépôt |
| P3 | **Tenue** | `library/almalinux` : `AlmaLinux/container-images` ; 1 mainteneur déclaré |
| P4 | **Tenue** | `library/centos` : absent ou illisible (rc 1 ; les deux cas ne sont pas distingués). L'image de `quay.io` ne porte pas d'annotation `source`, seulement `base.digest` et `created` (01/12/2026). **Le trou annoncé est réel** : aucune santé relevée pour CentOS Stream |
| P5 | **Tenue** | `cosign tree` : 0 entrée sur `debian:bookworm-slim`, `ubuntu:24.04` et `almalinux:9` de `docker.io/library` |
| P6 | **Tenue en partie** | Les manifestes d'attestation sont présents : 5 pour Debian, 6 pour Ubuntu, 4 pour AlmaLinux. Leur signature n'est pas lue à part : la 05 le faisait, pas J1 |
| P7 | **Tenue** | `quay.io/centos/centos:stream10` : 0 entrée ; 0 manifeste d'attestation. `quay.io/almalinuxorg/almalinux:9` : de même, sans annotation |
| P8 | **Tenue** | `snapshot.debian.org` : 302 vers le même hôte (`/file/…`), suivie une fois, puis 200. `InRelease` signé en ligne ; `Suite: oldstable`, `Date` du 11/07/2026 ; aucun champ `Valid-Until` |
| P9 | **Tenue** | `snapshot.ubuntu.com` : 200 du premier coup. `InRelease` signé en ligne, `Date` du 25/04/2024 : c'est la poche de sortie de noble, figée à la sortie de la version. **Limite** : ce 200 ne montre pas que l'horodatage est honoré, puisque cette poche serait la même sans instantané ; `noble-updates` lue à deux dates le trancherait (J2). `noble-updates` et `noble-security` ne sont pas lues |
| P10 | **Non tenue telle qu'écrite** | Les listes de `repo.almalinux.org/almalinux/` et de `vault.almalinux.org/` nomment toutes deux 9.0 à 9.9, plus `9`. Sur `repo`, 9.0 à 9.5 sont datées du 24/05/2025. Le contenu de chaque entrée n'est pas lu : on ignore si elle sert des paquets ou renvoie au vault. `repomd.xml.asc` est présent pour BaseOS 9 |
| P11 | **Tenue en partie** | `mirror.stream.centos.org` : `repomd.xml` (révision `10-stream`) et `.asc` présents ; qu'il ne garde que l'état courant **n'est pas mesuré** (un seul fichier lu). `composes.stream.centos.org/stream-10/production/` : 15 composes datés, du `CentOS-Stream-10-20261120.0` au `20261204.0`. La conservation est d'environ deux semaines dans cette liste ; ce qui est purgé et quand n'est pas lu |
| P12 | **Non tranchée** | Aucun des deux dépôts n'est archivé. Mais aucun n'a de release ni d'étiquette : au sens littéral, le critère « aucune release depuis plus de 12 mois » est rempli, comme pour les images Debian déjà classées « À surveiller » (doc 04, ligne 137). `AlmaLinux/container-images` : 17 commits en 90 jours, par 2 auteurs ; un fusionneur fait 65 des 69 PR fusionnées lues ; ni SECURITY.md ni Scorecard (n/d). `docker-debian-artifacts` : 0 commit en 90 jours sur la branche par défaut (la 05 lisait la branche `dist-amd64`, non comptée ici), dernier push le 23/11/2026 |

**Hôtes** :
- `gh` n'a nommé qu'`api.github.com`.
- `cosign` a nommé `auth.docker.io`, `index.docker.io` et `quay.io`.
- `crane` a nommé ces trois-là, plus **`github.com` (2 fois) et `hub.docker.com` (2 fois)**. Ces deux noms ne sont pas dans la liste accordée : **écart relevé, non expliqué avec certitude**. Ce sont aussi les valeurs des annotations `source` et `url` des images, que le mode verbeux de crane imprime avec le corps des manifestes : c'est l'explication probable, mais elle n'est pas prouvée. Hypothèse : seul le manifeste amd64 d'AlmaLinux porte ces deux URL dans ses propres annotations ; lu deux fois (`crane digest --platform` puis `crane manifest --platform`), il donnerait 2 et 2. Les index, qui portent aussi ces URL dans leurs descripteurs, ne compteraient alors pas, ce qui reste inexpliqué. Les journaux verbeux ont été vidés comme prévu, la vérification n'est donc plus possible.
- Côté `curl`, aucun hôte hors liste et aucune erreur.
- `production.cloudfront.docker.com` et `tuf-repo-cdn.sigstore.dev` n'apparaissent dans aucun journal verbeux.

**Lectures hors des gestes écrits**, sur des hôtes nommés : `library/centos` (geste 1, qui n'en nommait que trois) et la liste de `repo.almalinux.org/almalinux/` (geste 4 ne nommait que celle du vault). **Scorecard** : « n/d » ne distingue pas une absence d'analyse d'une requête échouée. **Relecture du conseiller** : le script `337ce5dd` n'a pas été relu avant le passage ; la relecture a eu lieu après `0dfbe746`, et a donné ces retouches (P9, P11, P12, formule des signatures, hypothèse de l'écart).

**Pour les verdicts du doc 04** (au propriétaire) :
- `AlmaLinux/container-images` : à inscrire, avec le choix entre `docker.io/library/almalinux` et `quay.io/almalinuxorg`.
- La base Ubuntu : hors GitHub (Launchpad), non relevée.
- L'image de CentOS Stream : amont non trouvé.
- Debian 12 : même dépôt que Debian 13, déjà inscrit.

Aucune signature n'est trouvée par `cosign tree` sur les cinq images (d'autres méthodes de signature ne sont pas cherchées). Toutes les sources lues portent une signature, non vérifiée (J2). Pour Ubuntu et CentOS Stream, ce qui se fige reste à lire : poches `-updates` et `-security` d'Ubuntu, conservation des composes de CentOS.
