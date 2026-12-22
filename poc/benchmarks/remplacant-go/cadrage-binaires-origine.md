# Vrais binaires d'origine au téléchargement : cadrage général, à sec

Écrit le 2026-12-06 après la réponse relevée à 22:23:02Z (`date -u`), **avant tout code**. Il n'y a ni mesure, ni rejeu.
Référence : Hermeto 0.64.0, lu dans `~/.cache/supply-chain-argo-l3/hermeto/src`, hors git. Les citations donnent le
fichier et la ligne, sans copier de code (GPL).

## 1. Décisions du propriétaire (mots tels quels)

- Questions 2 et 6 (relevé 21:43:33Z) : « on s'est mal compris, je veux utiliser les vrais binaires d'origine pour être
  fiable, je ne veux en aucun cas me substitué au binaire d'origine. Et il ne faut pas faire exécuter de script de fetch comme
  le fait hermeto appelé par les binaires d'origine car il y aurait un risque ».
- Phase (relevé 22:23:02Z) : « Aussi au téléchargement ».
- Scripts (même relevé) : « hermeto applique dejà ce principe, tu peux regarder son travail ».
- Q3 (relevé 21:43:33Z) : closure écrit lui-même ses SBOM, et syft, cdxgen ou un autre outil peuvent servir à les vérifier.

**Règle qui en découle, proposée** : le vrai binaire télécharge, mais aucun code d'un paquet ni du projet ne s'exécute
pendant le téléchargement. closure garde ses portes avant la première exécution du binaire. Après le téléchargement, il
contrôle chaque fichier contre le verrou et écrit le SBOM.

**Correction de l'additif de 22:23:02Z** : « pour chaque type » est trop fort. generic n'a pas de binaire d'origine. Pour
rpm et deb, Hermeto télécharge lui-même aussi (section 3). Ces types restent à trancher (D1).

## 2. Ce que Hermeto fait quand il lance le binaire (lu le 06/12)

Hermeto ne lance l'outil d'origine au téléchargement que pour quatre types. Il est le **plancher**, pas le plafond :
closure garde toutes ses portes validées, même là où Hermeto en a moins.

| Type | Commande de Hermeto | Blocage dans Hermeto (fichier:ligne) | Porte validée de closure | Écart |
|---|---|---|---|---|
| gomod | `go mod download -json` (`gomod/main.py`:803) | env propre : `GOPATH`, `GOCACHE`, `GOMODCACHE` temporaires, `GOSUMDB=sum.golang.org`, **`GOTOOLCHAIN=auto`** (`gomod/main.py`:749-756). Un Go plus récent est obtenu par `go install golang.org/dl/<version>@latest`, puis `<version> download` (`gomod/go.py`:205-226) | refus sans ligne `h1:` quels que soient `GOSUMDB`, `GONOSUMDB` et `GOPRIVATE` ; `vendor/` comparé aux zips contrôlés ; construction en `GOTOOLCHAIN=local` | sous `auto`, go peut télécharger et exécuter une chaîne d'outils, et Hermeto compile et lance un lanceur `golang.org/dl`. Proposé : `GOTOOLCHAIN=local`, la chaîne demandée par `go.mod` étant présente, sinon refus (N) |
| yarn 1 | `yarn install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile`, puis la même chose `--offline` avec un miroir (`yarn_classic/main.py`:114-168) | `YARN_IGNORE_SCRIPTS=true`, `YARN_IGNORE_PATH=true`, corepack sans invite ni spec du projet (`yarn_classic/main.py`:172-178) | aucune : yarn 1 n'est pas lancé aujourd'hui. Le verrou est réécrit, choix de l'outil | yarn 1 est **absent** de l'hôte et du cache corepack, et l'installer demande l'accord |
| yarn 2+ | `yarn install --mode skip-build`, ou `yarn workspaces focus` (`yarn/main.py`:485-492) | `.yarnrc.yml` réécrit : `enableScripts: false`, `checksumBehavior: throw`, `enableImmutableInstalls`, `ignorePath`, `enableTelemetry: false`, `unsafeHttpWhitelist` vide (`yarn/main.py`:342-352). Contraintes coupées en v4 (`yarn/main.py`:364-367). Greffons limités à une liste qui garde **`plugin-exec`** (`yarn/main.py`:306-327). `YARN_IGNORE_PATH` (`yarn/utils.py`:98) | portes du 04/12 et du 06/12 : `exec:`, git, http, `file:`, `portal:`, `link:`, greffons, `yarnPath` et clés hors liste blanche refusés ; scripts retirés de la copie ; porte `dependenciesMeta` ; canaris et témoins | Hermeto garde `plugin-exec`, pas closure. Le résultat `built: true` de Hermeto reste hors git |
| cargo | `cargo vendor --locked --versioned-dirs --no-delete --respect-source-config <sortie>` (`cargo/main.py`:112-132) | `.cargo/config*` du projet réduit aux registres alternatifs (`cargo/config.py`:124 et suivantes). Les configs des dossiers parents sont cachées (`cargo/config.py`:80 et suivantes), avec une note sur `credential-provider`. env réduit à `CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow` (`cargo/main.py`:144-145) | contrôle du `checksum` sha256 de chaque `.crate` ; crates git refusées ou complément relu | le commentaire de Hermeto attribue à cette variable d'empêcher cargo d'invoquer rustc (`cargo/main.py`:144) ; que `cargo vendor` ne lance aucun `build.rs` est une prédiction (N), à établir par canari |

Hermeto lance aussi :
- son propre lecteur Ruby pour bundler. `Bundler::LockfileParser` y lit le seul `Gemfile.lock`, pas le `Gemfile`
  (`bundler/scripts/lockfile_parser.rb`), avec `.bundle/` caché et `PATH` pour seul environnement (`bundler/parser.py`:43-75) ;
- `rpm -q --queryformat` sur chaque rpm téléchargé (`rpm/main.py`:103-109), et `createrepo_c` (`rpm/main.py`:460-465) ;
- git par GitPython, pour les dépendances git de pip, uv, npm, yarn et bundler (`scm.py`:323, `python/pip/main.py`:332,
  `python/uv/main.py`:248, `javascript/js_utils.py`:158, `bundler/gem_models.py`:19).

**npm, pnpm, pip, uv, Maven et generic** : aucun `run_cmd` ni `subprocess` dans leurs dossiers (grep du 06/12). Hermeto les
télécharge lui-même, à part git. Il n'y a donc **rien de Hermeto à lire** pour eux. Tout ce qui suit sur ce que leur binaire
exécute est une prédiction.

## 3. Tableau par type, à sec

Colonnes :
- **Binaire** : présent sur l'hôte (relevé du 06/12, `command -v`) ou absent ;
- **Commande candidate** : à mesurer ;
- **Fichiers du projet lus** : par le binaire, à mesurer ;
- **Forme écrite** : par le binaire ;
- **Contrôle de closure** : ce que closure peut encore recalculer contre le verrou.

**N** veut dire « non mesuré ». Aucune ligne n'est un résultat.

| Type | Binaire | Commande candidate | Fichiers du projet lus | Forme écrite | Contrôle de closure | Risque d'exécution à mesurer |
|---|---|---|---|---|---|---|
| gomod | go présent | `go mod download -json`, `GOTOOLCHAIN=local`, `GOFLAGS` vidé | `go.mod`, `go.sum`, `go.work` ; env `GO*` (N) | `GOMODCACHE` (`cache/download` : zip, `.mod`, `.info`) | h1 du zip et du `go.mod` contre `go.sum` : même forme qu'aujourd'hui | chaîne d'outils (`toolchain`) ; `GOFLAGS=-modfile` (N) |
| npm | npm présent | `npm ci --ignore-scripts` vers un cache vide, ou `npm cache add` par entrée (N) | `.npmrc` du projet et de l'utilisateur (N) | cache `_cacache` (N) | `integrity` de chaque archive ; forme à plat de la 06 à refaire depuis le cache (N) | scripts du cycle de vie ; `prepare` des dépendances git (N) |
| pnpm | pnpm présent | `pnpm fetch --ignore-scripts` (N) | `.npmrc`, `pnpm-workspace.yaml`, `.pnpmfile.cjs` (code, N) | magasin pnpm (N) | `resolution.integrity` | `.pnpmfile.cjs` exécuté à la lecture (N) |
| yarn 1 | **absent** | celle de Hermeto, section 2 | `.yarnrc`, `.npmrc` (N) | miroir hors ligne | `integrity` ou sha1 | `yarnPath` (`YARN_IGNORE_PATH`) |
| yarn 2+ | corepack présent | chapitre validé ; registre réel ou local (D2) | `.yarnrc.yml` réécrit | zips du cache | sha512 des zips (619/619 mesuré) | portes en place |
| cargo | cargo présent | celle de Hermeto, section 2 | `.cargo/config*` réduit | `vendor/` (crates dépaquetées) | `.cargo-checksum.json` contre `Cargo.lock` (N) ; le `.crate` d'origine n'est plus là | `credential-provider` ; `build.rs` (N) |
| pip | pip présent | `pip download --no-deps --require-hashes` (N) | `pip.conf`, env `PIP_*` (N) | fichiers tels quels | `--hash` de chaque fichier | **sdist** : pip peut lancer le backend de construction pour lire les métadonnées (N, point dur) |
| uv | **absent** | N | `uv.toml`, `pyproject.toml` (N) | N | `hash` par fichier | sdist, comme pip (N) |
| bundler | **absent** (`gem` et `ruby` présents) | `bundle cache` ou `gem fetch` par entrée (N) | **`Gemfile` : du Ruby** ; `.bundle/config` | `vendor/cache` (N) | `CHECKSUMS` | évaluation du `Gemfile` (N, point dur) ; `gem fetch` ne lit pas le `Gemfile` (N) |
| Maven | mvn présent | `mvn dependency:go-offline` (N) | `pom.xml`, `.mvn/`, `settings.xml` | dépôt local `~/.m2` (N) | `checksum` de `lockfile.json` | les greffons sont du code téléchargé et exécuté (N, point dur) |
| generic | aucun | closure garde le téléchargement (D1) | — | — | inchangé | — |
| rpm | **absent** (pas de dnf ni de rpm) | dnf `download` (N) | config dnf (N) | fichiers tels quels | sha256 du verrou | scriptlets non lancés au téléchargement (N) |
| deb | apt-get présent | `apt-get download` (N) | sources apt (N) | fichiers tels quels | sha256 du verrou | N |
| sous-modules git | git présent | `git` (déjà le vrai binaire) | `.gitmodules` | dépôt | commit entier | crochets git (N) |
| composer | **absent** (pas de php) | `composer install --no-scripts --no-plugins` (N) | `composer.json` | N | `shasum` (N) | greffons composer (N) |
| poetry, Pipfile | **absents** | N | N | N | empreintes du verrou | sdist (N) |
| conan | conan présent | N | **`conanfile.py` : du Python** | N | N | évaluation de la recette (N, point dur) |
| gradle | gradle présent | N | **scripts de build : du code** | N | N | évaluation des scripts (N, point dur) |
| nuget | dotnet présent | `dotnet restore` (N) | **projets MSBuild** (`Exec` possible) | N | `contentHash` | cibles MSBuild (N, point dur) |
| meson, cmake | meson absent, cmake présent | N | **`CMakeLists.txt` : du code** | N | N | évaluation (N, point dur) |

**Points durs** : un type où le binaire ne peut pas télécharger sans évaluer du code du projet ou d'un paquet (pip et uv
sur sdist, bundler par `bundle`, Maven, conan, gradle, nuget, cmake) n'est pas tenu par la règle tant qu'une mesure ne
montre pas une commande sûre. Pour ces types, il y a trois issues : refus, maintien du téléchargement par closure, ou commande
plus étroite (par exemple `gem fetch` par entrée, à mesurer). Le choix se fera à partir de ce tableau mesuré.

## 4. Décisions qui reviennent au propriétaire

- **D1, types sans binaire d'origine au téléchargement** (generic ; rpm et deb si dnf et apt ne sont pas retenus) : closure
  garde le téléchargement, à confirmer.
- **D2, yarn 2+** (chapitre validé) : aujourd'hui, closure télécharge et yarn lit un registre local qui sert les fichiers
  recontrôlés. Sous « aussi au téléchargement », yarn joindrait-il le vrai registre, comme dans Hermeto ?
- **D3, forme de sortie** : le binaire écrit sa propre forme (`_cacache`, `vendor/`, `~/.m2`…). Deux voies :
  - closure remet la fermeture dans sa forme actuelle après contrôle, et les consommateurs de la 05 et de la 06, l'égalité de
    la façade avec Hermeto et la comparaison à l'oracle gelé restent possibles ;
  - la forme du binaire est gardée, et ces trois points sont à refaire type par type.
- **Ordre des chapitres** : un type par chapitre, chacun cadré, prédit et commité avant son code, avec canaris et témoins
  comme pour yarn. Proposé : **gomod d'abord**. C'est un type du service, Hermeto donne un modèle, et go est présent.
- **Q7** prend une dimension de plus : l'image de prefetch doit porter chaque binaire retenu.

## 5. Prédictions générales (à tenir dans chaque chapitre)

- **G1** : tout refus tenu aujourd'hui reste tenu quand le binaire télécharge : les 177 refus de l'oracle, les portes
  validées et les témoins négatifs du cadrage.
- **G2** : aucun canari de paquet ni du projet ne se déclenche au téléchargement. Pour chaque protection, un témoin montre que
  le canari se déclenche si la protection est coupée.
- **G3** : chaque fichier écrit par le binaire est contrôlé contre le verrou avant d'entrer dans la fermeture. Un fichier
  altéré par un registre de banc est refusé.
- **G4** : le SBOM de closure est inchangé à forme égale (mêmes composants, arêtes, portées et licences), puis vérifié par
  un outil tiers (Q3).
- **G5** : aucune poussée, aucune installation et aucun téléchargement de base (Grype) sans accord.

## Correction du 2026-12-06, après relecture du conseiller (avant les questions D1 et D2)

- **deb** : ce n'est pas un type de Hermeto ([verdicts-konflux.md](verdicts-konflux.md), l. 58), et Hermeto n'a pas de module
  deb. La phrase de la section 1, « Pour rpm et deb, Hermeto télécharge lui-même aussi », ne vaut que pour rpm : il y
  télécharge par `async_download_files` (`rpm/main.py`:28 et 366), puis vérifie (`rpm/main.py`:375).
- **plugin-exec** : ce n'est pas un écart. D'après sa documentation (`yarn/main.py`:307-321), l'entrée est gardée pour que yarn
  puisse lister les paquets et que Hermeto signale un protocole refusé, et elle n'a aucun effet en v4. L'endroit où Hermeto
  refuse `exec:` n'est pas lu : N.
- **gomod** : Hermeto lance d'autres commandes go que `go mod download`. Il lance `go env` (`GOVERSION`, `GOWORK`,
  `GOTELEMETRY` : `go.py`:247 et 538, `main.py`:677), `go telemetry off` (`main.py`:680), `go work edit -json`
  (`go.py`:319), `go list -e -deps` (`main.py`:693), `go list -e -m -json` (`main.py`:870), `go clean -modcache`
  (`utils.py`:12), et `go mod vendor` ou `go work vendor` quand le projet vendorise (`main.py`:1448). Le chapitre gomod devra
  les traiter un par un.
- **pip** : « aucun `run_cmd` » est trop fort. pip appelle le module cargo de Hermeto pour les paquets Rust
  (`python/pip/rust.py`:14 et 111), donc `cargo vendor` (`cargo/main.py`:118-121).
- **N** : « sous `auto`, go peut télécharger et exécuter une chaîne d'outils » et « le `.crate` d'origine n'est plus là »
  ne sont ni lus ni mesurés : N.
- **G3** : elle ne tient que là où le binaire laisse le fichier que nomme le verrou. Ce n'est pas le cas de `cargo vendor`,
  qui dépaquette les crates. Là, le contrôle porte sur ce qu'il écrit à la place (N), et le choix de forme (D3) se fera dans
  le chapitre du type.
- **D3** n'est pas posée maintenant. Pour gomod, la forme ne change pas, car go écrit le `cache/download` que consomme la 05.
  D3 sera posée dans chaque chapitre où la forme change.

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-06T22:32:42Z)

- **Ordre** : « gomod d'abord (Recommandé) ». Le premier chapitre est gomod, cadré et prédit avant son code.
- **D1** : « closure garde (Recommandé) ». closure continue de télécharger generic, rpm et deb et de contrôler chaque fichier
  contre le verrou. Rien ne change pour ces trois types.
- **D2** : « Vrai registre ». Pour yarn 2+, yarn joindra lui-même le vrai registre, comme dans Hermeto. Les portes, les
  canaris et les témoins restent, et closure recontrôle ensuite les zips contre `yarn.lock`. Le coût est consigné : les 3
  zips sur 622 sans somme dans `yarn.lock` perdent leur preuve par empreinte de l'archive, et ce qui la remplacera n'est pas
  mesuré. Le chapitre validé change donc. Il sera rouvert dans son propre chapitre, après gomod sauf avis contraire.
- **Encore ouverts** : D3 (forme de sortie, posée par chapitre), Q7 (image, qui doit aussi porter chaque binaire retenu), la
  section 10 de [verdicts-suite.md](verdicts-suite.md), et « `provided` vaut `build` ».

**Correction du 2026-12-06 (cadrage gomod)** : « Pour gomod, la forme ne change pas » est faux. L'arborescence
`cache/download` reste la même, mais le contenu change. Sur go-oras et go-yq, la sortie de Hermeto a 27 et 33 zips, contre 35
et 41 pour closure, et elle a en plus des `.info`, des `.ziphash` et des fichiers `sumdb/`. Cette phrase figurait aussi dans
l'option « gomod d'abord » de la question d'ordre. Détail : [cadrage-gomod-binaire.md](cadrage-gomod-binaire.md).

**Correction du 2026-12-11 (cadrage yarn 1)** : dans la section 2, la ligne yarn 1 dit que le second lancement de Hermeto est
« la même chose `--offline` ». C'est inexact : il ajoute `--skip-integrity-check` et n'a pas `--frozen-lockfile`
(`yarn_classic/main.py`:137-142 et 168). Détail : [cadrage-yarn1-binaire.md](cadrage-yarn1-binaire.md).

**Correction du 2026-12-22 (cadrage uv)** : le tableau de la section 3 donne uv « absent ». Il l'est du `PATH`, mais uv 0.13.9
est dans le magasin Nix de l'hôte. Et la forme écrite, laissée à N, est lue : uv ne garde que des arbres décompressés, ni la
roue ni le sdist. Détail : [cadrage-uv-binaire.md](cadrage-uv-binaire.md).
