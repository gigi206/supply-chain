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
