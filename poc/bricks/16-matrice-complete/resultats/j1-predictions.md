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
