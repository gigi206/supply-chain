# fermeture : remplaçant de Hermeto, en Go

**Prototype** écrit du 2026-12-04T00:14:05Z au 2026-12-04T01:02:07Z (`date -u`), après la validation par le propriétaire de l'[état en vigueur](../etat-en-vigueur.md) (« je valide », option O3 en Go) et sa demande : « tu codes tout sans t'arrêter en go, […] un programme propre et découpé ». Le [verdict de faisabilité](../faisabilite-go.md) et les [prédictions](../predictions-prototype.md) ont été commités avant la première ligne de code. Mesures et verdicts : [verdicts-prototype.md](../verdicts-prototype.md).

Un seul binaire, **sans aucune dépendance tierce** : la bibliothèque standard de Go 1.24 seulement (`go.mod` sans `require`). Il se construit hors réseau :

```bash
CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod go build -trimpath -ldflags='-s -w -buildid=' -o fermeture ./cmd/fermeture
```

## Ce qu'il fait

| Pièce | Sous-commande | Rôle | Référence |
|---|---|---|---|
| R | `fermer` | lit les verrous, télécharge (https, hôtes revus, redirections comprises), **contrôle chaque fichier contre le verrou avant de l'écrire**, refuse ce qui manque ou ne suit pas son empreinte | port de `fermer.py` (gelé à `2c396824`) : mêmes chemins, mêmes preuves, mêmes refus |
| R | `proposer` | complément à relire pour les entrées sans empreinte (confiance au premier relevé, dite comme telle) | `fermer.py --proposer` |
| S | (dans `fermer`) | `bom.json` (CycloneDX 1.6) et `bom.spdx.json` (SPDX 2.3) : composants de l'oracle, plus **arêtes**, **portée** quand le verrou la dit, **licences déclarées** dans les archives contrôlées | aucun oracle (Hermeto n'écrit ni arête, ni portée, ni licence) |
| E | `env`, `injecter`, `deballer` | environnement de construction hors réseau : variables et réglages (Go, npm, pip, cargo, Maven, NuGet, bundler, git), dossier vendor de cargo, verrous npm et yarn 1 réécrits vers la fermeture, dépôts git servis | `generate-env`, `inject-files` de Hermeto ; `fermer.py --deballer` |
| — | `lire` | lecture seule des verrous (entrées et arêtes), sans réseau | banc différentiel |

```bash
fermeture fermer <sources> <sortie> '[{"type": "gomod"}, {"type": "npm", "path": "web"}]' [--complement f.json] [--reglage f.json] [--roues] [--cache dossier]
fermeture proposer <sources> '<paquets>' [--cache dossier]
fermeture env <sortie> <dossier-de-travail> [--format sh|json]     # écrit <dossier-de-travail>/fermeture.env
fermeture injecter <sortie> <sources> '<paquets>'                  # verrous npm et yarn 1 réécrits sur place, originaux gardés
fermeture deballer <sortie> <dossier>                               # dépôts git nus ; écrit le chemin du réglage git
fermeture lire <sources> '<paquets>'
```

Codes de sortie de `fermer` : 0 fermeture complète, 2 refus (la fermeture écrite ne contient que des fichiers contrôlés), 1 refus global (verrou illisible, sortie non vide…), 64 usage.

**Types lus** (22) : `gomod`, `npm`, `pnpm`, `yarn` (1 et 2+), `cargo`, `pip`, `uv`/`x-uv`, `bundler`, `maven`/`x-maven` (maven-lockfile), `generic` (artifacts.lock.yaml), `rpm` (rpms.lock.yaml, **sans oracle**), et au-delà de Hermeto : `composer`, `conan`, `meson`, `cmake`, `sousmodules`, `poetry`, `pipfile`, `gradle`, `nuget`.

**Règles tenues** (celles de `fermer.py`) : aucun code du projet ni d'une dépendance n'est exécuté ; aucun gestionnaire de paquets n'est lancé ; seul `/usr/bin/git` sert (ou `FERMETURE_GIT`, chemin absolu), sans configuration du poste, sans crochet, en https, à un commit entier, chaque objet relu et son nom recalculé ; rien n'est écrit avant d'avoir été vérifié ; une entrée sans empreinte forte est refusée, sauf complément relu. Le **cache** (`--cache`) est en lecture seule et n'est pas cru : chaque fichier lu passe les mêmes contrôles qu'un fichier reçu.

## Découpage

```
cmd/fermeture/            la commande (sous-commandes réparties en lire.go, fermer.go, env.go)
internal/
  valeur/                 valeurs lues, dictionnaire ordonné (l'ordre du verrou compte, comme en Python)
  pyrepr/                 repr() de Python (raisons de refus identiques à l'oracle)
  format/
    jsonstrict/           JSON ordonné, clés en double refusées ; écriture comme json.dumps de Python
    yamlstrict/           port de yaml_strict.py (sous-ensemble strict, tout le reste refusé)
    tomlstrict/           TOML strict (Cargo.lock, uv.lock, poetry.lock, pyproject.toml, Cargo.toml)
    inistrict/            configparser strict (meson .wrap, .gitmodules)
    xmlarbre/             arbre XML (Gradle, POM, nuspec), DTD refusée
  commun/                 entrée, refus, empreintes, PURL, fusion, chemins (realpath de Python recopié), urlsplit
  verrous/                un lecteur par format : entrées, arêtes, têtes ; lecture.go recense les 22 types
  reseau/                 client https limité aux hôtes revus, redirections contrôlées ; cache en lecture seule
  empreinte/              hachages, h1 de Go, NuGet sans signature de dépôt
  depotgit/               objets git relus, dépôt nu superficiel en tar USTAR égal octet pour octet à l'oracle
  fermeture/              pièce R : avant (lecture, PyPI, Gradle, npm à plat), sources (un téléchargement par type),
                          git, après (crates cachées, conan, go.mod, vendor/), fermer (enchaînement, fermeture.json), proposer
  licences/               licences déclarées : package.json, Cargo.toml, METADATA/PKG-INFO, gem, POM, nuspec, en-tête rpm
  sbom/                   pièce S : modèle (composants de l'oracle + arêtes, portée, licences), CycloneDX 1.6, SPDX 2.3
  environnement/          pièce E : env, vendor cargo, settings Maven, nuget.config, injection npm/yarn 1
banc/sonde-{yaml,toml,ini} sondes des bancs différentiels des lecteurs stricts (hors du produit)
```

## Ce qui n'est pas couvert, ou pas comme l'oracle

- **xz** : `.tar.xz` des archives source Python (Cargo.lock cachés) refusé avec sa raison, faute de décodeur dans la bibliothèque standard.
- **Textes des refus** : le *fait* de refuser est égal à l'oracle partout où il est mesuré ; le texte diffère parfois (1 168 sur 13 980 cas altérés), et une exception de Python autre qu'un refus (KeyError…) est un refus ordinaire ici.
- **Complément** : relu entier au chargement (une empreinte illisible refuse le passage), là où l'oracle refuse l'entrée concernée.
- **Pièce E** : pnpm, yarn 2+, composer, conan, CMake, meson, Gradle et rpm n'ont pas de réglage de gestionnaire ; leurs fichiers contrôlés sont sous `deps/`. cargo : dépendances git non servies par le dossier vendor. Seules Go et npm sont mesurées par une construction hors réseau (sample-app) ; pip, cargo, Maven, NuGet, bundler et yarn 1 : réglages écrits, construction non mesurée.
- **injecter** : pour npm, même réécriture que Hermeto 0.64.0 (`javascript/npm/resolver.py`, l. 208-209 : `resolved` vers `file://…`, `integrity` gardée), sans réécrire les `package.json` des espaces de travail ; pour yarn 1, choix de l'outil (Hermeto sert yarn 1 par un miroir hors ligne).
- **Maven** : `MAVEN_ARGS` reprend les propriétés de Maven Resolver mesurées par `fermetures/hors_reseau_images.py` (l. 194 à 196) pour les sommes de confiance.
- **rpm** : arborescence de Hermeto 0.64.0 (`rpm/main.py`, l. 38, 313 et 355 : `deps/rpm/<arch>/<repoid>/<fichier>`) ; « sans-depot » quand le verrou ne donne pas de `repoid`, choix de l'outil.
- **Pièce S** : licences de Go absentes (aucune n'est déclarée ; la détection relève de la brique 13b) ; licences hors de la forme SPDX gardées en nom (CycloneDX) ou en `licenseComments` (SPDX) ; portée « test » lue seulement chez Maven ; arêtes pip, generic, rpm, conan, Gradle : aucune (leurs verrous n'en portent pas).
