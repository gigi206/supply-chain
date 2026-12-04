# Remplaçant de Hermeto en Go : verdicts des prédictions du prototype

**Écrit** à partir de 2026-12-04T01:02:07Z (`date -u`). Prédictions : [predictions-prototype.md](predictions-prototype.md), commitées avant le code (`57102cea`), non réécrites. Outil : [fermeture/](fermeture/README.md). Journaux : [resultats/](resultats/).

## 1. Bilan en une phrase

Tous les types de `fermer.py` sont tenus en Go, sans dépendance tierce, à une exception écrite : xz. Les lecteurs et la pièce R sont **égaux à l'oracle partout où ils ont été mesurés**. Les pièces S et E et le lecteur rpm sont **écrits et essayés, sans oracle** : rien ne dit qu'ils sont justes au-delà des essais nommés ci-dessous.

## 2. Ce qui est égal à l'oracle (mesuré)

| Mesure | Journal | Résultat |
|---|---|---|
| Lecteurs, sur les 251 verrous de cinq corpus (15 070 entrées comparées) | `lecteurs-diff-1.txt` | **0 écart** (entrées, ordre et refus) |
| Lecteurs, 13 980 textes altérés (60 par verrou, tirage `random.Random(1)`) | `lecteurs-diff-alterations-1.txt` | **0 écart** ; 1 168 refus au texte différent (pas des écarts) |
| YAML strict, 27 655 textes ; TOML, 800 fichiers ; INI, 38 textes | bancs des lecteurs stricts (commit `1c249c88`) | **0 écart** |
| Pièce R, sample-app (gomod et npm) | — | `deps/` et `fermeture.json` identiques ; `bom.json` identique octet pour octet hors ajouts de S |
| Pièce R, les 13 vrais projets de `reel.py` (npm, pnpm, pip, uv, cargo, gomod, yarn 4 ; 5 025 fichiers, 2,18 Go) | `fermetures-reelles-1.txt`, `fermetures-reelles-2.txt` (binaire final) | **13 sur 13** égaux sur trois points : `deps/` (chemin et sha256), `fermeture.json` octet pour octet, `bom.json` octet pour octet hors ajouts. Au premier passage, 10 sur 13, voir Q8 |
| Témoins négatifs sur sample-app : archive npm altérée, zip Go altéré octet ou contenu, `go.mod` altéré, `go.sum` et `integrity` altérés dans les sources | `temoins-1.txt` | **6 sur 6** : mêmes PURL refusées, même code de sortie, aucun fichier altéré sous `deps/`, chez l'oracle comme chez le Go |
| Tests unitaires Go : tar git, deflate, PURL, h1 (valeurs relevées sur l'oracle), réseau, cache, crate, JSON, fermeture de bout en bout avec un faux réseau | `go test ./...` | tous passent |

Le banc des fermetures réelles passe par un cache en lecture seule. Ce cache est fait des fichiers que l'oracle avait déjà reçus, et il est donné **aux deux côtés**. Ce qui n'y est pas vient du réseau, pour les deux aussi : index de PyPI, métadonnées du registre npm, dépôts git.

## 3. Ce qui est écrit sans oracle (essayé, non prouvé)

| Pièce | Essai | Résultat | Ce qui manque pour conclure |
|---|---|---|---|
| E (gomod, npm) | sample-app construit **sans réseau** (`unshare -rn`) depuis la fermeture Go, avec `env` et `injecter` | binaire `99ddc97c…`, `web/dist/index.html` `4edbd0c5…`, `marked.umd.js` `aced5612…` : **les trois empreintes de référence** du banc B | les autres types (pip, cargo, Maven, NuGet, bundler) : réglages écrits, aucune construction mesurée |
| S, arêtes | `lire` sur le corpus, puis `fermer` sur les 13 projets | arêtes pour 11 types (tableau Q9) ; 0 pour pip, generic, rpm, conan, Gradle | aucune référence pour dire qu'une arête est juste ; résolution des `node_modules` et choix des versions Go non confrontés à `npm ls` ni `go mod graph` |
| S, licences | 13 projets | 4 856 licences déclarées lues, dont 4 694 faites d'identifiants de la liste SPDX 3.23 (copie du cache, schéma de CycloneDX) | Maven, NuGet, gem et rpm non mesurés sur un vrai projet |
| S, formats | — | CycloneDX 1.6 : identique à l'oracle hors ajouts ; SPDX 2.3 : écrit | aucun schéma SPDX 2.3 dans le cache, aucun validateur JSON Schema installé, base de Grype absente : **aucune lecture par un consommateur** |
| rpm | 15 verrous de Hermeto lus | 15 sur 15 lus (290 entrées) | aucun oracle ; téléchargement non essayé (hôtes de Red Hat hors de la liste revue : réglage nécessaire) |

## 4. Verdicts

| N° | Prédiction (résumé) | Verdict | Mesure |
|---|---|---|---|
| Q1 | Bibliothèque standard seule, construit avec `GOPROXY=off` | **tenue** | `go.mod` sans `require` ; toutes les constructions faites en `GOPROXY=off` |
| Q2 | ≥ 95 % des appels de lecteur égaux à la première mesure complète | **tenue** | première mesure : 251 sur 251 (100 %). Premier passage avec altérations : 4 633 sur 4 660 (99,4 %), écarts corrigés ensuite |
| Q3 | Premier écart dû au TOML ou à `quote` | **démentie** | TOML et `quote` : 0 écart. Les premiers écarts (passage altéré) viennent de trois causes : `Path.resolve()` sur un lien cassé (realpath recopié depuis Python 3.13), l'itération de Python sur un dictionnaire, et un `KeyError` de Python sur un paquet cargo sans version |
| Q4 | Port de `yaml_strict` égal sur tous les YAML du corpus | **tenue** | 0 écart sur 157 fichiers et leurs altérations |
| Q5 | sample-app : mêmes chemins et sha256 sous `deps/` | **tenue** | 3 fichiers identiques ; `fermeture.json` identique octet pour octet |
| Q6 | Trois témoins négatifs refusés pareil, aucun fichier altéré | **tenue** | six témoins au lieu de trois, tous tenus |
| Q7 | Mêmes composants ; S n'ajoute que `dependencies` et `scope` | **démentie en partie** | composants identiques octet pour octet ; mais S ajoute aussi `licenses`, ce que la prédiction ne disait pas |
| Q8 | `.git.tar` égal octet pour octet | **démentie à la première mesure** | 3 projets en écart : `tarfile` laisse devmajor et devminor vides (NUL) hors périphériques. Corrigé, puis 3 sur 3 égaux, et le test unitaire garde la valeur de l'oracle |
| Q9 | Arêtes pour npm, pnpm, yarn 1, yarn 4, cargo, uv, poetry, composer, NuGet, bundler, Maven ; aucune pour pip, generic, rpm, conan ; gomod par les `go.mod` | **tenue** | corpus : npm 653, pnpm 26, yarn 6 062, cargo 139, uv 12, poetry 80, composer 780, NuGet 315, bundler 7 756, Maven 1 438, gomod 87 (lecteur) et 76 pour go-oras (go.mod contrôlés) ; pip, generic, rpm, conan : 0 |
| Q10 | `dev` lu pour npm, pnpm, yarn, composer, poetry, Pipfile ; `build` par requirements-build et conan ; `test` seulement Maven ; rien de deviné | **démentie en partie** | `test` : Maven seul (73 arêtes). Mais `build` vient aussi de Maven : plugins, extensions, portée `provided` et `system` (553 arêtes). La structure du verrou le dit, sans rien deviner, mais la prédiction ne le disait pas. La correspondance `provided` vers `build` est une **lecture de l'outil**, à confirmer |
| Q11 | Licences pour npm, cargo, Python, Maven (POM) ; aucune pour gomod | **tenue pour npm, cargo, Python ; Maven non mesurée** | npm 474/474, 584/584 et 522/522 ; cargo 54/54 et 88/88 ; Python 205/207 et 1 155/1 157 ; Maven : aucun projet Maven dans les 13 |
| Q12 | SPDX 2.3 validé par le schéma s'il est dans le cache | **non vérifiée** | le `spdx.schema.json` du cache est la liste des licences de CycloneDX, pas le schéma d'un document SPDX 2.3 |

## 5. Choix faits par défaut, à confirmer (questions 2 à 9 de l'état en vigueur)

- **« Comme Hermeto » (q. 2)** : même *résultat* sans lancer d'outil, comme l'oracle. yarn 4 passe par le registre, avec une preuve « différée » (q. 6). Rien d'autre n'est lancé que `/usr/bin/git`.
- **Banc (q. 3)** : aucun générateur tiers n'a servi d'oracle. Les seules références sont `fermer.py` et les empreintes de référence du banc B.
- **rpm (q. 4)** : lecteur écrit, sans oracle.
- **Ce que le verrou ne porte pas (q. 8)** : refus, ou complément relu, comme l'oracle.
- **Journaux GPL (q. 9)** : rien n'est poussé.

## 6. Limites connues

- xz non lu, à cause de la bibliothèque standard.
- Surrogates isolées dans le JSON : Go les remplace par U+FFFD, Python les garde.
- Unicode 15.0 pour Go 1.24, 15.1 pour Python 3.13. Écart possible sur un caractère neuf, jamais rencontré.
- « Plus rapide » n'est pas mesuré comme tel. Les durées ne sont qu'indicatives, sur un cache chaud et la même machine : yarn-traefik 7,9 s en Go contre 21,3 s pour l'oracle ; pnpm-ni 3,8 s contre 0,7 s. Le Go y relit chaque archive pour les licences, ce que l'oracle ne fait pas.
