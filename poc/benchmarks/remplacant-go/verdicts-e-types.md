# Pièce E des types non mesurés : verdicts

Mesures du 2026-12-04, de 12:58:42Z à 13:25Z (`date -u`). Prédictions écrites et commitées avant toute mesure :
[predictions-e-types.md](predictions-e-types.md) (`c9dd6f0b`). Outils installés par mise (`ad4f44b8`, tâche `outils:remplacant`).
Mesures à la main sous `~/.cache/supply-chain-argo-l3/remplacant-go/e-types-2/`, puis rejouées par le banc
[banc/pieces_e_types.sh](banc/pieces_e_types.sh), branché dans `rejeu_final.sh`.

Binaires : `94dc899d` (celui du rejeu final précédent) pour l'état d'avant ; `eb05e217` pour les mesures à la main après les
changements de `env` ; `d3fff632` pour le banc (13:27:00Z à 13:28:20Z, 18 lignes sur 18 tenues). Seule différence entre les deux
derniers : une ligne de commentaire en tête d'`environment.go`, qui décale les numéros de ligne inscrits dans le binaire.
`d3fff632` est reproduit à l'identique par une seconde construction.

Chaque essai : hors réseau (`unshare -rn`), `HOME` et caches neufs, `closure.env` sourcé, sources du projet intactes sauf
mention. Témoin : une archive que le passage sain a réellement consommée, changée après `env` (lien rompu, l'original de la
fermeture reste intact).

## Bilan par type

| Type | Cas | État | Témoin |
|---|---|---|---|
| Maven | `maven_e2e` (corpus de Hermeto), 1 008 fichiers, 0 refus avec le complément du premier banc | **1 : `env` seul** ; « Loaded 1008 trusted checksums », BUILD SUCCESS | `tomcat-embed-core-11.0.14.jar` (un des 33 jars de la fermeture retrouvés dans le jar produit) : « Checksum validation failed » |
| meson | CLI11 (catch2), SQLiteCpp (sqlite3, gtest) | **1 : `env` seul**, après ajout de `MESON_PACKAGE_CACHE_DIR` à `env` | archive source changée : « Incorrect hash for source » (les deux) |
| CMake | Hexi, ninja (googletest par FetchContent) | **1 : `env` et un argument nommé par l'outil** (`cmake … $CLOSURE_CMAKE_ARGS`), après ajout des déclarations FetchContent à `env` | googletest changé : « SHA256 hash … does not match expected value » (les deux) |
| pnpm | `antfu/ni`, pnpm 12.26.0 | **2 : registre HTTP du banc** (`registre_banc.py`), 396 archives servies, aucune autre demande | `typescript-6.0.3.tgz` : « ERR_PNPM_TARBALL_INTEGRITY », rien d'altéré installé |
| yarn 2+ | Traefik `webui`, yarn 4.18.0 | **2 : registre HTTP du banc**, 619 archives servies, aucune autre demande | `react-icons-5.7.0.tgz` : « YN0018 … doesn't match the expected checksum », rien d'altéré installé |
| NuGet | `bitwarden/server` `src/Api`, 159 fichiers, 0 refus | **3 : non construit** (hôte et fermeture, détail plus bas) | sans objet |
| Gradle | `gradle/gradle`, seul cas réel | **3 : non construit**, non essayé (28 refus de la fermeture) | sans objet |
| conan | `choll/xtr` | **3 : non construit**, non essayé (1 refus, `env` n'écrit rien) | sans objet |
| composer | `composer/composer` | **non mesuré** | sans objet |

## Changements de l'outil (pièce E seulement)

`fetch` et l'arborescence de la fermeture ne changent pas. `env` écrit en plus :

- **meson** : `MESON_PACKAGE_CACHE_DIR=<sortie>/deps/meson`. meson y prend les archives des wraps et les contrôle contre
  `source_hash` et `patch_hash` (vu par les témoins).
- **CMake** : `<travail>/cmake/closure.cmake`, une ligne `FetchContent_Declare(<nom> URL file://… URL_HASH SHA256=…)` par
  archive de `deps/cmake/<nom>/`, et `CLOSURE_CMAKE_ARGS=-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=<fichier>`. C'est la voie c du premier
  banc (`hors_reseau_cmake.py`). CMake garde la première déclaration d'un nom : celle du projet, qui pointe vers le réseau, est
  ignorée, et les options qu'elle portait aussi (`SOURCE_SUBDIR`, correctifs…). CMake ne lit ce fichier que par une variable de
  cache : la construction doit passer `$CLOSURE_CMAKE_ARGS`. Un nom qui a plusieurs archives n'est pas déclaré (signalé).

Le binaire change donc : rejeu entier de `rejeu_final.sh` à faire sur le commit final.

## Détail des écarts et causes

**Maven.** Sans le complément, la fermeture refuse les 372 `.pom` dérivés (règle de l'oracle) ; avec lui, rien n'est refusé.
Le jar produit embarque 33 jars de la fermeture. Maven 3.10.2 et Java 27 (hôte), là où le premier banc avait Maven 3.9.16 en
Java 21 : même résultat (BUILD SUCCESS).

**pnpm.** Trois voies essayées, dans l'ordre :

1. `env` tel quel : pnpm va chercher sur registry.npmjs.org.
2. Registre `file://` sur `deps/npm`, la forme de Hermeto (qui vise pnpm 11) : refusé par pnpm 12 (« URL scheme is not
   allowed »).
3. Verrou réécrit vers les archives locales (`tarball: file://…`) : refusé aussi (« a registry-style dependency path is backed by
   a non-registry resolution », 522 entrées).

Il reste le registre HTTP. Aides du banc, nommées : `pnpm_config_manage_package_manager_versions=false` (sinon pnpm 12 veut
basculer sur la version épinglée par le projet, pnpm 11.20.0, et la télécharger) et `PNPM_CONFIG_TRUST_LOCKFILE=true` (variable
que Hermeto pose lui aussi). La forme de Hermeto avec pnpm 11.20.0 n'est pas mesurée : cette version n'est pas installée.
Premier témoin, pris sur `@esbuild/linux-x64` : pnpm a refusé l'intégrité, n'a pas installé le paquet (optionnel) et a fini
avec le code 0. D'où le témoin final sur un paquet non optionnel.

**yarn 4.** yarn 4.18.0 (tâche `outils:yarn`), `enableScripts: false` du projet. Le registre du banc sert les archives ; yarn
les convertit et contrôle la somme du verrou (`cacheKey` 10c0). Aide du banc : `YARN_UNSAFE_HTTP_WHITELIST=127.0.0.1`, car
yarn refuse le HTTP simple par défaut.

**Fermeture suffisante, service absent.** Pour pnpm 12 et yarn 2+, la fermeture contient tout ce que l'installation demande :
aucune demande hors fichiers servis, aucun 404. L'outil ne fournit pas de registre. En ajouter un (sous-commande qui tourne
pendant la construction) changerait le contrat de la pièce E : décision du propriétaire.

**NuGet.** Trois essais :

- **a**, sources intactes : `global.json` exige le SDK 10.0.103, et l'hôte n'a que le 11.0.100. Cause : chaîne de l'hôte.
- **b**, aide du banc : `rollForward` passé à `latestMajor`. Le SDK MSBuild `Bitwarden.Server.Sdk` (déclaré dans `global.json`,
  `msbuild-sdks`) est introuvable. Cause : fermeture. `packages.lock.json` ne liste pas les SDK MSBuild, l'outil ne lit pas
  `msbuild-sdks`, et ces paquets n'ont pas d'empreinte dans `global.json` (ils demanderaient un complément).
- **c**, aide du banc : `nuget.config` de l'outil posé en configuration utilisateur. Le résolveur de SDK interroge toujours
  nuget.org. **Non expliqué.**

La restauration des 159 paquets du verrou n'a donc pas été atteinte.

**Gradle.** Seul cas réel : Gradle lui-même (`gradle/gradle`). La fermeture a 28 refus : 7 « signature PGP ou empreinte faible
seulement », et des fichiers absents des 6 dépôts du réglage (dont une archive d'Android Studio). Côté `env`, les fichiers de
Gradle sont sous `deps/maven`, donc `env` écrit des réglages Maven, que Gradle ne lit pas. Il faudrait un script d'initialisation
qui redirige les dépôts : non écrit, non mesuré.

**conan.** Sur `choll/xtr`, `propose` donne 16 empreintes (premier usage, dit comme tel). Avec ce complément, la fermeture
garde 16 fichiers de recettes et 4 archives de sources. Un refus reste : l'archive Windows de cmake, hors de la liste revue
(conandata liste toutes les plateformes). `env` n'écrit rien pour conan. conan construit en exécutant les recettes : aucun
moyen de lui servir la fermeture n'a été essayé.

**composer.** L'image cdxgen locale contient PHP 8.3.33 et composer 2.10.3, sans tirage. Mais la fermeture garde les commits
git en tar, et le premier banc servait composer par un mandataire de rejeu et des zips refaits par le banc
(`hors_reseau_images.py`, `php`). Sans moyen fourni par l'outil, rien n'est mesuré.

## Prédictions face aux mesures

| Type | Prédit | Mesuré |
|---|---|---|
| Maven | état 1, témoin refusé | conforme |
| NuGet | état 3 probable (packs de ciblage net8/net9) | état 3, mais pour d'autres causes : SDK 10.0.103 exigé, SDK MSBuild absent de la fermeture (cible net10.0, pas net8/net9) |
| pnpm | état 3 en l'état, `file://` suffirait | état 3 en l'état ; `file://` **refusé** par pnpm 12 ; état 2 par registre HTTP |
| yarn 2+ | état 2 au mieux | conforme |
| CMake | état 1 si `env` écrit la voie c | conforme, avec un argument à passer |
| meson | état 1 avec `MESON_PACKAGE_CACHE_DIR` | conforme |
| Gradle | état 3 | conforme, non essayé |
| conan | état 3 | conforme, non essayé ; la fermeture a aussi des sources (4 archives), pas seulement les recettes |
| composer | non mesurable sans image PHP | une image locale a PHP ; non mesuré pour une autre raison (aucun moyen de servir) |

## Hors outil, sur la machine

- Réseau : `fetch` (Maven, NuGet, meson, CMake, conan) et `propose` (conan) ; clone de `bitwarden/server` au commit
  `0db6e880`.
- Dossiers : `~/.cache/supply-chain-argo-l3/remplacant-go/e-types-2/`.

## Rejeu final sur le commit de l'outil modifié

`rejeu_final.sh` sur `397f1bf8`, de 13:37:46Z à 13:56:39Z, binaire `d3fff632` ([resultats/rejeu-final-4.log](resultats/rejeu-final-4.log)) :
tests Go 15 paquets ; lecteurs 251 cas et 13 980 altérés sans écart (messages différents : 3 et 1 168, comme avant) ; sondes
YAML, TOML, INI sans écart ; pièce R 43 sur 43 ; témoins 6 sur 6 et 7 sur 7 ; sample-app aux mêmes empreintes ; deb et rpm
inchangés (162 et 222 paquets installés, repodata sans écart, PURL rpm égales à Hermeto) ; arêtes 13 cas égaux aux
gestionnaires ; témoins deb/rpm 6 sur 6 ; pièce E précédente (pip, Bundler, cargo, yarn 1) tenue ; nouveau banc 18 lignes sur
18 ; SPDX 45 sans faute, CycloneDX 45 valides.

## Correction du 2026-12-04, 15:21:02Z : pnpm se sert par fichiers

Le verdict « pnpm 12 : état 2, registre HTTP nécessaire » était faux : l'essai du registre `file://` (voie 2) n'avait pas
`PNPM_CONFIG_TRUST_LOCKFILE=true`, et son refus (« URL scheme is not allowed ») venait de la recherche de métadonnées du
contrôle de politique de pnpm, que `trustLockfile` supprime. Relevé par le conseiller, puis remesuré (pnpm 12.26.0,
`antfu/ni`, fermeture du rejeu `56153384`, hors réseau, `HOME` et caches neufs) :

| Essai | Résultat |
|---|---|
| forme exacte de Hermeto 0.64.0 : archives à plat `<portée>-<nom>-<version>.tgz`, `tarball` = nom de fichier dans le verrou, `.npmrc` `registry=file://…`, `trustLockfile` | **refus** : « relative URL without a base » (pnpm 12 ne joint pas le nom au registre `file://`) |
| registre `file://` sur `deps/npm` de la fermeture (forme `<nom>/-/<fichier>.tgz`), `trustLockfile`, verrou intact | **construit** : 396 paquets installés, code 0 |
| témoin : `typescript-6.0.3.tgz` changé (lien rompu) | **refus** : « ERR_PNPM_TARBALL_INTEGRITY », aucun fichier altéré installé |

pnpm passe donc en **état 2 → état 1 possible** : la fermeture suffit, et deux variables suffisent (`npm_config_registry` ou
`pnpm_config_registry` vers `file://<sortie>/deps/npm/`, `PNPM_CONFIG_TRUST_LOCKFILE=true`). `env` ne les écrit pas encore :
pas codé, pas mesuré par `env` seul. Aide du banc encore nécessaire : `pnpm_config_manage_package_manager_versions=false`, car le
projet épingle pnpm 11.20.0 et l'hôte a pnpm 12.26.0 (cause : chaîne de l'hôte). pnpm 11.20.0 n'est pas mesuré (non installé).

yarn 4.18.0 : registre `file://` refusé (« UnsupportedProtocolError … Unsupported protocol "file:" »), mesuré au même moment.
Sans service, la seule autre voie par fichiers serait de fabriquer les zips du cache de yarn, c'est-à-dire faire le travail de
yarn : écartée. Hermeto, lui, exécute yarn pendant le prefetch (`yarn install --mode skip-build`, `yarn/main.py`, l. 492).

## pnpm servi par env (2026-12-04, 15:29:16Z à 15:29:55Z)

Accord du propriétaire (« Oui, fais-le »). `env` écrit `pnpm_config_registry=file://<sortie>/deps/npm/` et
`PNPM_CONFIG_TRUST_LOCKFILE=true` dès que la fermeture a des paquets npm ; npm et yarn 1 ignorent ces réglages. La façade
hermeto accepte `pnpm` et refuse par son nom un verrou pnpm qui a des entrées hors registre (`tarball`, `repo`, `directory`),
que pnpm irait chercher lui-même. Mesures (pnpm 12.26.0, `antfu/ni`, aide du banc nommée :
`pnpm_config_manage_package_manager_versions=false`, le projet épinglant pnpm 11.20.0) :
- par konflux-build-cli ([banc/konflux_pnpm.sh](banc/konflux_pnpm.sh)) : prefetch code 0, 2 variables pnpm dans
  `prefetch.env`, sortie déplacée vers le point de montage annoncé (aucun chemin d'écriture dans les fichiers lus à la
  construction), 396 paquets installés hors réseau ; témoin (`typescript-6.0.3.tgz` changé) refusé
  (`ERR_PNPM_TARBALL_INTEGRITY`), aucun fichier altéré installé ;
- par `env` seul : banc `pieces_e_types.sh` (rejeu final ci-dessous) ;
- témoins de la façade : `pnpm` remplacé par `x-uv` (refus par son nom), 4 sur 4.

pnpm passe en état 1. yarn 2+ reste refusé (yarn refuse `file:`), en attendant la décision du propriétaire : garder le
refus, ou exécuter yarn au prefetch comme Hermeto.

Rejeu final sur `4347e7c1`, de 15:30:14Z à 15:50:27Z, binaire `eddbebbe` ([resultats/rejeu-final-7.log](resultats/rejeu-final-7.log)) :
tous les bancs tenus, pièce R 43 sur 43 ; pnpm par `env` seul construit (396 paquets, `typescript@6.0.3` installé) et témoin
refusé ; pnpm par konflux-build-cli comme ci-dessus ; témoins de la façade 4 sur 4.
