# yarn 1 téléchargé par le vrai yarn : cadrage et prédictions, à sec

Écrit le 2026-12-11, à partir du relevé `date -u` de 16:09:24Z, **avant tout lancement de yarn 1** et avant tout code.

- **Décision d'ouverture** : « yarn 1 (Reco.) », relevé `date -u` juste après la réponse : 2026-12-11T16:04:15Z. Les autres
  options étaient Maven et « S'arrêter là ».
- **Cadre général** : [cadrage-binaires-origine.md](cadrage-binaires-origine.md). Décisions du propriétaire : « Aussi au
  téléchargement » et pas de script de fetch.
- **Différence avec npm, pnpm, pip et bundler** : Hermeto 0.64.0 **lance** yarn 1 au téléchargement. Il y a donc un
  **plancher de Hermeto**, lisible en fichier et ligne. closure, qui télécharge aujourd'hui lui-même les archives de yarn 1,
  est en deçà de Hermeto pour le principe du propriétaire.
- **Changement d'outil commun** : le premier changement de l'outil de ce chapitre corrige aussi le libellé de `gem.go`:438
  (« Laisser nommé », bundler). Le test sera commité avant le code, et un `rejeu_final.sh` complet suivra (71 min 57 s au rejeu 38).

**N** veut dire « non mesuré ». Rien de ce qui suit n'est un résultat de yarn 1 lancé.

## 1. Lectures préalables (non prédites)

### Hermeto 0.64.0 (`~/.cache/supply-chain-argo-l3/hermeto/src`, `hermeto/core/package_managers/javascript/`, hors git)

- **Contrôles avant yarn** (`yarn_classic/main.py`:199-235) : refus si `yarn.lock` manque, si ce n'est pas un verrou v1, ou si
  le projet est en PnP.
- **Version** (`yarn_classic/main.py`:237-247) : `yarn --version` doit être dans [1.22.0, 2.0.0), sinon erreur.
- **Deux lancements** (`yarn_classic/main.py`:114-168), dans le **dossier des sources lui-même** (`yarn/utils.py`:38,
  `cwd=source_dir`) :
  1. `yarn install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile`, qui remplit le cache
     de yarn ;
  2. `yarn install --disable-pnp --ignore-engines --no-default-rc --non-interactive --skip-integrity-check --offline`, avec
     `YARN_YARN_OFFLINE_MIRROR=<sortie>/deps/yarn-classic` et `YARN_YARN_OFFLINE_MIRROR_PRUNING=false` (l. 166-167), qui
     remplit le miroir hors ligne depuis le cache.
- **Correction du tableau du 06/12** ([cadrage-binaires-origine.md](cadrage-binaires-origine.md), section 2). Il disait que le
  second lancement était « la même chose `--offline` ». C'est inexact : ce lancement ajoute `--skip-integrity-check` et
  **n'a pas `--frozen-lockfile`** (l. 137-142, le drapeau ne vient qu'avec `frozen_lockfile=True`, que l. 168 ne passe pas).
- **Environnement** (`yarn_classic/main.py`:171-179 et `yarn/utils.py`:29-36) : seulement `PATH` hérité,
  `COREPACK_ENABLE_DOWNLOAD_PROMPT=0`, `COREPACK_ENABLE_PROJECT_SPEC=0`, `YARN_IGNORE_PATH=true`, `YARN_IGNORE_SCRIPTS=true`,
  `YARN_NETWORK_TIMEOUT=600000` et `NODE_USE_SYSTEM_CA=1`. Il n'y a ni `HOME` neuf ni copie jetable, et `node_modules` est
  écrit dans les sources.
- **Après yarn** : Hermeto ne recalcule **aucune** empreinte. Il s'en remet au contrôle d'intégrité de yarn. Il relit le nom du
  paquet dans les archives d'URL et de git (`yarn_classic/resolver.py`:214-251, 366-391), puis refuse les collisions de noms
  dans le miroir (`yarn_classic/main.py`:250 et suivantes).
- **Environnement de construction** (`yarn_classic/main.py`:182-196) : `YARN_YARN_OFFLINE_MIRROR=${output_dir}/deps/yarn-classic`,
  `YARN_YARN_OFFLINE_MIRROR_PRUNING=false`.
- **Mandataire** : aucun pour yarn 1.
- **Origine du yarn de Hermeto** (`Dockerfile` lu en entier) : node vient de `node:24.21-bookworm-slim`, et la seule chose copiée
  est le dossier de corepack (l. 51-52). `yarn` est la cale de corepack (l. 58). Sous `COREPACK_ENABLE_PROJECT_SPEC=0`,
  corepack prend sa version par défaut. **N** : quelle version, d'où corepack la tire au premier lancement, et avec quel
  contrôle. L'image ne prépare aucun yarn.

### yarn 1.22.22 (licence BSD-2-Clause), source lu sans lancer yarn

Lu par `grep` et `sed`, sans réseau (`docker run --network none`), dans `/opt/yarn-v1.22.22/lib/cli.js` de l'image `node:24`
déjà présente (`39c2dd42b7e8`).

- **`packageManager`** (l. 88892-88908) : sans `COREPACK_ROOT` (lancé hors de corepack) et sans `SKIP_YARN_COREPACK_CHECK`,
  un `packageManager` qui n'est pas `yarn@0.` ou `yarn@1.` fait écrire une erreur, puis `exit(1)` (l. 88907). Le scénario
  `yarn_classic_corepack_ignored` porte `yarn@3`.
- **`--no-default-rc`** (l. 57499) : saute la recherche des `.yarnrc` en chaîne (`findRc`). `--use-yarnrc <fichier>` charge
  quand même le fichier nommé (l. 57505-57512). **N** : si cela couvre aussi les `.npmrc`, comme le dit l'aide (l. 88720).
- **`yarn-path`** : appliqué sauf si `YARN_IGNORE_PATH` est vrai (l. 89254). Il est relatif au `.yarnrc` qui le porte
  (l. 57491). C'est du code du projet qu'on exécuterait.
- **Variables de l'appelant** : `npm_config_*` est fusionné dans la configuration (l. 31952). `YARN_*` est lu : **N**.
- **Scripts** : drapeau `--ignore-scripts` (l. 6675) ou option `ignore-scripts` de la configuration (l. 41067).
- **Nom des fichiers du miroir** : `TarballFetcher.getTarballMirrorPath` (l. 63411 et suivantes), à dériver de ce source, pas
  de `utils.py` de Hermeto (GPL).

### Ce que fait closure aujourd'hui pour yarn 1

- **Lecture** (`fermeture/internal/lockfiles/yarn.go`:236 et suivantes) :
  - refus d'un descripteur en double ;
  - refus de « yarn.lock does not match package.json », ce qui couvre l'équivalent de `--frozen-lockfile` avant tout
    téléchargement ;
  - espaces de travail lus ;
  - entrées de type `npm`, sans `Flat`.
- **Qui télécharge** : le client de closure, `f.npm` (`sources.go`:51-90).
  - Écriture sous `deps/npm/<nom>/-/<fichier>`, ou `deps/npm-url/<16 hex>/<fichier>` pour une autre URL.
  - Les dépendances git sont clonées par le vrai git, crochets coupés.
  - Une entrée `file` est contrôlée dans les sources, et toute empreinte du verrou doit correspondre, sha1 compris
    (`before.go`:135-143).
- **Construction (pièce E)** : `closure inject` réécrit `yarn.lock` vers `file://` (`environment/inject.go`:24-37). C'est
  un choix de l'outil, différent du miroir de Hermeto.
- **Façade** : la même voie. Le lockfile est injecté sur une copie (`internal/hermeto/fetch.go`:416), et il n'y a pas de
  `deps/yarn-classic` ni de variables `YARN_YARN_OFFLINE_MIRROR`.
  - **Égalité de la façade avec Hermeto sur yarn 1 : N.** Aucun banc lu ne la mesure : `banc/file_racine.sh`:62 écarte yarn1
    de la comparaison à Hermeto, et `grep yarn_classic banc/` ne donne que `chemins_file`, `pieces_e`, `diff_fermetures` et
    `file_racine`.
- **Mandataire** : aucun pour yarn 1, comme Hermeto (`regproxy/plan.go`:56, 136-145 ; `regproxy/settings.go`:304, 323).
- **Rejeu 38** :
  - `pieces_e` : `yarn_classic_e2e` installé, 51 paquets, et témoin « Integrity check failed » ;
  - `chemins_file` : 4 OK ;
  - `file_racine` : 8 OK (closure et façade : ok, absent, altéré, dossier) ;
  - `local_racine` : 2 OK (closure : dedans, hors) ;
  - `diff_fermetures` : 3 scénarios yarn 1 face à l'oracle.

### Corpus : les 8 scénarios yarn 1 de Hermeto (`tests/integration/yarn_classic/scenarios`)

Comptes tirés des `yarn.lock` par un script de lecture (scratchpad, hors git). Pour git, le `#<40 hex>` est un commit, pas une
empreinte d'archive.

| Scénario | Issue attendue par Hermeto | Registre (integrity) | URL (sha1 seul) | git | fichier (sha1 seul) | Bloc sans `resolved` |
|---|---|---|---|---|---|---|
| `yarn_classic_e2e` | succès | 52 | 1 | 1 | 2 | 1 |
| `yarn_classic_e2e_multiple_packages` (2 paquets) | succès | 72 + 72 | 0 | 0 | 0 | 0 |
| `yarn_classic_invalid_checksum` | « Integrity check failed for "@colors/colors" » | 53 | 1 | 1 | 2 | 0 |
| `yarn_classic_updating_frozen_lockfile_fails` | « Your lockfile needs to be updated » | 53 | 1 | 1 | 2 | 0 |
| `yarn_classic_offline_mirror_collision` | « Tarball collision in the offline mirror » | 0 | 2 (Nexus local de Hermeto) | 0 | 0 | 0 |
| `yarn_classic_lifecycle_scripts` | succès, aucun script lancé | 0 | 0 | 0 | 0 | 0 |
| `yarn_classic_corepack_ignored` | `yarn@1.22.` malgré `packageManager: yarn@3` | 0 | 0 | 0 | 0 | 0 |
| `yarn_classic_yarn_path_ignored` | `yarn@1.22.` malgré `.yarnrc` `yarn-path` vers `yarn-3.6.1.cjs` | 0 | 0 | 0 | 0 | 0 |

Les URL de `offline_mirror_collision` visent un Nexus de test de Hermeto, absent ici : ce scénario ne peut servir qu'en lecture.

### yarn 1 sur l'hôte

- `command -v yarn` : absent. corepack est présent (node 22.22.0 de mise), et son cache n'a que yarn 4.18.0.
- L'image `node:24` locale porte yarn 1.22.22 (`/opt/yarn-v1.22.22`, node v24.24.0). Elle sert déjà à la construction de
  `pieces_e`, jamais au téléchargement.

## 2. Conception proposée (à sec, à revoir après les mesures)

1. **Binaire** : `CLOSURE_YARN1` (chemin absolu) ou `yarn` du `PATH`. Version 1.22.x seule, sinon refus de tous les paquets
   yarn 1 avec la raison. La forme d'installation (cale corepack ou yarn autonome) est une question au propriétaire
   (section 3).
2. **Portes avant yarn**, transposées de yarn 2+ (`closure/yarn.go`:3-17) et de la lecture actuelle, qui restent toutes :
   - formes de `resolved` admises : registre `https` des hôtes revus, URL `https` revue, git revu, `file:` dans les sources,
     `link:` et espace de travail. Tout autre forme est refusée ;
   - `.yarnrc` et `.npmrc` du projet : lus par la porte, puis retirés de la copie ;
   - `yarn-path` : refusé ;
   - `packageManager` : selon la forme d'installation (section 3) ;
   - collision de noms dans le miroir : refusée avant yarn, comme Hermeto la refuse après.
3. **Copie jetable** des sources, sans `node_modules`, avec les `scripts` retirés (`StripScripts`, comme yarn 2+). yarn n'écrit
   jamais dans les sources, contrairement à Hermeto.
4. **Commande** :
   - celle de Hermeto, en deux lancements, plus `--ignore-scripts` explicite et `--frozen-lockfile` **gardé** au second
     lancement (N : compatible avec `--skip-integrity-check --offline`) ;
   - **un seul lancement** avec le miroir dès le premier est une variante à mesurer (N). Hermeto en fait deux à cause d'un
     problème de concurrence du miroir, dont la nature n'est pas lue.
5. **Environnement vidé**, comme pour pip et yarn 2+ :
   - `PATH` réduit à node et yarn, `HOME` et cache neufs ;
   - `YARN_IGNORE_PATH=true`, `YARN_IGNORE_SCRIPTS=true`, `YARN_NETWORK_TIMEOUT` ;
   - TLS : `NODE_USE_SYSTEM_CA=1` et `SSL_CERT_FILE` de l'appelant (décision « Magasin système » de yarn 2+) ;
   - aucun `YARN_*` ni `npm_config_*` de l'appelant ; stdin sur `/dev/null`.
6. **Contrôle après yarn**, que Hermeto ne fait pas :
   - chaque fichier du miroir correspond à une seule entrée du verrou ;
   - empreinte contrôlée : `integrity` (sha512) quand le verrou la donne, sinon sha1 du fragment de `resolved` ;
   - une entrée à **sha1 seul** (URL ou `file:`) entre seulement avec la règle du complément relu, comme aujourd'hui
     (`pieces_e` : complément TOFU) ;
   - un fichier en trop ou manquant fait refuser le paquet, tout ou rien ;
   - `yarn.lock` de la copie inchangé après yarn (témoin).
7. **Forme de sortie (D3)** : posée après les mesures (section 3).

## 3. Décisions qui reviendront au propriétaire

- **Juste après le commit de ce cadrage, l'installation de yarn 1**, avec sa forme. Rien n'est installé sans accord.
  - **Cale corepack**, comme Hermeto (`corepack yarn@1.22.22`). La version est épinglée, et `COREPACK_ROOT` est posé, donc la
    vérification de `packageManager` de yarn 1 ne s'applique pas. **N** : le contrôle de corepack sur l'archive.
  - **yarn 1.22.22 autonome**, épinglé dans `mise.toml`. **N** : le backend mise ou aqua, et sa vérification (signature `.asc`
    des versions de yarn 1).
  - **yarn de l'image `node:24` locale** : rien à télécharger. En contrepartie, node 24 au lieu du node 22 de mise, et une
    extraction depuis une image.
- **Après les mesures** :
  - **dépendances git** : yarn les clone (comme Hermeto, crochets N), ou closure garde le clone (crochets coupés) et les donne
    à yarn ;
  - **D3** : miroir `deps/yarn-classic` avec les variables de Hermeto (égalité de la façade), ou forme actuelle `deps/npm` avec
    réécriture du verrou ;
  - **prix des entrées à sha1 seul** : leur preuve reste le sha1 du verrou, plus le complément relu.

## 4. Mesures avant le code (prédictions écrites ici, avant tout lancement)

Elles demandent un yarn 1, donc l'accord d'installation. Elles se font sur une copie, sous `unshare -rn` quand le réseau n'est
pas nécessaire.

| Mesure | Ce qui est lancé | Prédiction |
|---|---|---|
| Y0 | `yarn --version` dans l'environnement vidé | `1.22.22` ; aucun fichier écrit hors du `HOME` neuf |
| Y1 | `yarn_classic_yarn_path_ignored`, commande de la section 2 | `yarn-3.6.1.cjs` jamais exécuté (canari : un `yarn-path` vers un script qui écrit un fichier, fichier absent) |
| Y2 | `yarn_classic_lifecycle_scripts` | code 0, aucun script lancé (canari : chaque script écrit un fichier, aucun fichier) |
| Y3 | `.yarnrc` et `.npmrc` du projet, d'un parent et du `HOME`, avec un `registry` canari | sous `--no-default-rc`, aucun lu (aucune demande vers le canari) ; N pour `.npmrc` |
| Y4 | `YARN_REGISTRY` et `npm_config_registry` canaris chez l'appelant | non transmis : aucune demande vers le canari |
| Y5 | `yarn_classic_corepack_ignored` | dépend de la forme : sous corepack, `1.22.22` ; en autonome sans `SKIP_YARN_COREPACK_CHECK`, erreur de la l. 88896 et code 1 |
| Y6 | `yarn_classic_e2e` sur le vrai réseau | code 0 ; 52 archives du registre, 1 d'URL et 1 de git dans le miroir ; chaque sha512 égal au verrou ; `yarn.lock` inchangé |
| Y7 | `yarn_classic_invalid_checksum` sur le vrai réseau | refus par yarn (« Integrity check failed ») ; refus aussi par le contrôle de closure si on le force |
| Y8 | `yarn_classic_updating_frozen_lockfile_fails` | refusé par la lecture de closure (« does not match package.json ») avant tout lancement de yarn |
| Y9 | un seul lancement avec miroir face à deux lancements | même miroir, au fichier et à l'octet près (N) |
| Y10 | sous `unshare -rn` | yarn échoue sur le réseau ; closure refuse, sans fichier dans la sortie |

## 5. Bancs touchés (à adapter après le code, chacun rejoué seul, puis le rejeu complet)

`pieces_e.sh` (yarn 1), `chemins_file.sh`, `file_racine.sh` et `file_racine.py`, `diff_fermetures.py` (3 scénarios),
`c2_annotations.sh`, puis un banc neuf du chapitre (canaris Y1 à Y5, Y10). Les témoins sous mandataire (403, archive altérée)
demandent un **porteur**, car yarn 1 demande l'URL absolue de `resolved` et ne prend aucun mandataire. Le choix du porteur se
fera avant les prédictions de ces témoins (N).

## 6. Ce que ce chapitre ne fait pas

- Pas de mandataire pour yarn 1 (comme Hermeto).
- Ni Maven, ni uv, ni les sdists de pip.
- Pas de changement de yarn 2+.
- Pas de comparaison au fichier près avec le miroir de Hermeto, sauf si D3 retient sa forme.

## Additif après relecture du conseiller (relevé `date -u` : 2026-12-11T16:15:05Z), avant la question d'installation

### Lectures en plus (sans lancer yarn)

- **Précédent yarn 2+** :
  - yarn 4.18.0 est entré par la tâche `outils:yarn` de `mise.toml`. `corepack install` y lit un `packageManager` qui porte
    le sha512, sous `COREPACK_HOME=$POC_OUTILS/corepack`, puis le lancement se fait sous `COREPACK_ENABLE_NETWORK=0` ;
  - au téléchargement, closure transmet les `COREPACK_*` de l'appelant (`YarnEnviron`, `closure/yarn.go`:348-361), sauf
    `COREPACK_ENV_FILE`, forcé à 0. Le réseau de corepack n'est coupé qu'au banc (`cadrage-yarn-registre.md`, l. 335-336).
- **corepack 0.34.0** (node 22.22.0 de mise, `lib/node_modules/corepack/dist/lib/corepack.cjs`) :
  - yarn par défaut : `1.22.22+sha1.ac34549e6aa8e7ead463a7407e1c7390f61a6610` (l. 21795) ;
  - à l'installation, si la spec porte une empreinte, seule cette empreinte est comparée à l'archive (l. 22332-22333) ;
  - sans empreinte, corepack vérifie la signature du registre npm avec ses clés intégrées, puis le sha512 de l'`integrity`
    (l. 22323-22330). `COREPACK_INTEGRITY_KEYS` vide ou à 0 saute cette vérification (l. 22432-22434) ;
  - `COREPACK_ENABLE_NETWORK=0` interdit tout téléchargement (l. 21950, 22022) ;
  - `COREPACK_ROOT` est posé avant de lancer le gestionnaire (l. 22419). **N levé** : lancé par corepack 0.34.0, yarn 1 ne fait
    pas le contrôle de `packageManager` de sa l. 88892 ;
  - `COREPACK_DEFAULT_TO_LATEST` différent de 0 peut changer la version par défaut après une installation (l. 22352-22362).
- **Fichiers de réglages lus par yarn 1.22.22** :
  - sans `--no-default-rc`, `getPossibleConfigLocations` lit `./.npmrc` et `./.yarnrc`, ceux du `HOME`, ceux de
    `${prefix}/etc` et ceux de **chaque dossier parent** (`cli.js`, l. 31871-31889) ;
  - avec `--no-default-rc`, `enableDefaultRc` est faux (l. 89160, 41120), et ces emplacements sont sautés, `.npmrc` compris.
    Seuls restent les fichiers `--use-yarnrc` (l. 31860-31868). Le N de `.npmrc` devient « lu, à confirmer par Y3 ».
- **`package.json` parents** : `findPackageManager` (l. 89467) cherche le `packageManager` ; les espaces de travail peuvent
  remonter vers un parent. N, à couvrir par un canari (Y11).
- **Mandataire dans Hermeto** : `grep -i proxy` dans `javascript/yarn_classic/` ne donne rien. Les réglages de mandataire de
  `config.py`:199-234 portent sur npm, pnpm et yarn 2+, pas sur yarn 1.
- **Image `node:24` locale** : `node@sha256:2eff7bfe375e165896a9398f15ec98647a1882909c9fb31fca16dd3e1dfe3624`, créée le
  2026-12-09. C'est une étiquette flottante, donc un véhicule de mesure, pas une forme d'installation.

### Corrections

- **Y6 était faux tel qu'écrit.** Le sha512 du verrou ne vaut que pour les 52 entrées du registre. L'URL n'a qu'un sha1, et
  l'entrée git n'a aucune empreinte d'archive : son `#<40 hex>` est un commit. La section 2.6 appliquait de même « sha1 du
  fragment » à un commit, ce qui est faux pour git.
  - **Y6 corrigé** : 52 sha512 égaux au verrou ; l'archive d'URL égale au sha1 du verrou ; l'archive git fabriquée par yarn
    est comparée au clone de closure au même commit (mêmes fichiers, comme les entrées conditionnelles de yarn 2+).
  - Si cette comparaison ne tient pas, l'entrée git reste N, avec son prix nommé.
- **Hôtes joints (Y12, nouveau)** : sur `yarn_classic_e2e`, yarn ne joint que `registry.yarnpkg.com`, l'hôte de l'entrée URL
  (`github.com`, puis sa redirection vers `codeload.github.com`) et l'hôte git. Aucune demande de mise à jour ni de
  télémétrie. C'est une prédiction à falsifier : comme pour gem, une redirection suivie hors de la liste revue serait un recul.
- **Parents (Y11, nouveau)** : une copie placée sous un parent piégé (`.yarnrc` avec `yarn-path` canari, `.npmrc` avec un
  registre canari, `package.json` avec `packageManager` et `workspaces`), comme YP0 à YP7. Prédiction : aucun canari lu ni
  exécuté sous `--no-default-rc` et `YARN_IGNORE_PATH`. Pour `package.json`, N.
- **Mesures sans installation** : Y0 à Y4, Y10 et Y11 peuvent se faire avec le yarn de l'image `node:24`, sous
  `--network none`. Elles seraient à rejouer sur la forme retenue.

### Règle pour la forme d'installation

Quelle que soit la forme, rien ne télécharge yarn pendant un prefetch : le binaire est posé avant, épinglé et vérifié, et
closure refuse s'il manque. Pour yarn 1, closure **forcerait** `COREPACK_ENABLE_NETWORK=0`, au lieu de transmettre celui de
l'appelant comme pour yarn 2+.

## Forme d'installation : « corepack (Reco.) » (relevé `date -u` juste après la réponse : 2026-12-11T17:09:48Z)

La question donnait trois options : corepack, yarn autonome (`.asc`) et « Mesurer d'abord ». La réponse vaut accord pour
installer yarn 1.22.22 par corepack, par une tâche `outils:yarn1` de `mise.toml`, sur le modèle d'`outils:yarn`.

### Tâche `outils:yarn1` et prédictions (avant le lancement)

- La tâche lance `corepack install`, sur un `packageManager` `yarn@1.22.22` **sans empreinte**, sous
  `COREPACK_HOME=$POC_OUTILS/corepack` et `COREPACK_DEFAULT_TO_LATEST=0`, sans `COREPACK_INTEGRITY_KEYS` ni
  `COREPACK_NPM_REGISTRY`.
- Elle relit ensuite les métadonnées publiées par le registre (`registry.npmjs.org/yarn/1.22.22`) et compare :
  - `dist.shasum` au défaut de corepack ;
  - `dist.integrity` à l'empreinte écrite par corepack.
- Puis elle lance `corepack yarn@1.22.22 --version` sous `COREPACK_ENABLE_NETWORK=0`, dans un dossier vide.

| Prédiction | Contenu |
|---|---|
| I-1 | `corepack install` rend le code 0. corepack vérifie la signature du registre (l. 22323-22330) : pas d'erreur de signature |
| I-2 | `dist.shasum` = `ac34549e6aa8e7ead463a7407e1c7390f61a6610`, le défaut de corepack ; `.corepack` porte `sha512.<integrity publiée>` |
| I-3 | `corepack yarn@1.22.22 --version` rend `1.22.22` sous `COREPACK_ENABLE_NETWORK=0` |
| I-4 | yarn 4.18.0 est inchangé dans le même `COREPACK_HOME` (`.corepack` : sha256 `89199138f25c591e…` avant) ; aucun `lastKnownGood.json` n'est créé ; `bin/` est inchangé (`yarn`, `yarnpkg`) |

### Installation (2026-12-11T17:10:33Z à 17:10:34Z, `mise run outils:yarn1` sur `f87f88af`, code 0)

| Prédiction | Mesure | Verdict |
|---|---|---|
| I-1 | code 0, « Adding yarn@1.22.22 to the cache... », sans erreur de signature | conforme |
| I-2 | `dist.shasum` = `ac34549e…`, défaut de corepack ; `.corepack` : `sha512.a6b2f7906b721bba…2bb3137e`, égal à l'`integrity` publiée | conforme |
| I-3 | `1.22.22` sous `COREPACK_ENABLE_NETWORK=0` | conforme |
| I-4 | `.corepack` de 4.18.0 : sha256 `89199138f25c591e…`, inchangé ; pas de `lastKnownGood.json` ; `bin/` inchangé (liens du 03/11) | conforme |

yarn 1.22.22 est dans `$POC_OUTILS/corepack/v1/yarn/1.22.22`. L'archive contient un `preinstall.js`. Que corepack l'ait
extrait sans le lancer est N : l'installation n'a pas été tracée.

## Banc des mesures Y (`banc/yarn1_binaire.sh`, `banc/yarn1_miroir.py`) : précisions et témoins, prédits avant le lancement (relevé `date -u` : 2026-12-11T17:13:15Z)

**Lancement de yarn** : `corepack yarn@1.22.22`, version fixée par closure, dans une copie. L'environnement est vidé :
- `PATH` = node 22.22.0 de mise, `/usr/bin` et `/bin` ;
- `HOME` neuf, `COREPACK_HOME` des outils ;
- `COREPACK_ENABLE_NETWORK=0`, `COREPACK_ENABLE_PROJECT_SPEC=0`, `YARN_NETWORK_TIMEOUT`, `NODE_USE_SYSTEM_CA=1` ;
- blocages `YARN_IGNORE_PATH=true` et `YARN_IGNORE_SCRIPTS=true` ;
- commande de la section 2 : `install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile
  --ignore-scripts` ;
- `strace` relève `connect`, les envois et `execve`.

Ce banc ne retire pas les `scripts` de la copie : il mesure les blocages de yarn seuls. Chaque blocage a un témoin T, lancé sans
lui.

| Mesure | Précision ou prédiction en plus de la section 4 et de l'additif |
|---|---|
| Y0 | 0 fichier écrit hors du `HOME` neuf |
| Y1 | code 0, canari `yarn-path` absent |
| T1 | sans `--no-default-rc` ni `YARN_IGNORE_PATH` : canari `yarn-path` écrit |
| Y2 | code 0 ; aucune exécution de `sh` |
| T2 | sans `--ignore-scripts` ni `YARN_IGNORE_SCRIPTS` : code non nul, au moins une exécution de `sh` |
| Y3 | `config get registry` rend `https://registry.yarnpkg.com` ; `config list` ne montre aucun canari |
| T3 | sans `--no-default-rc` : `config get registry` rend un canari (`.yarnrc` du projet) ; `config list` montre des canaris `.yarnrc` et `.npmrc` |
| Y4 | sans retrait de closure, yarn lit `YARN_REGISTRY` et `npm_config_registry` : les deux canaris paraissent dans `config list`. C'est la raison de l'environnement vidé |
| Y5 | `corepack yarn@1.22.22` : `1.22.22` ; cale `yarn` de corepack sous `COREPACK_ENABLE_PROJECT_SPEC=0` : `1.22.22` tiré du cache (N) ; hors corepack (`bin/yarn` de 1.22.22) : erreur de `packageManager`, code 1 |
| Y6 | codes 0 et 0 ; 54 fichiers dans le miroir (52 + 1 + 1) ; registre 52 sur 52 au sha512, URL 1 sur 1 au sha1, git 1 sur 1 égal au clone (N) ; 0 fichier sans entrée ; `yarn.lock` inchangé |
| Y12 | premier lancement : noms `registry.yarnpkg.com`, `github.com` et `codeload.github.com`, sans autre adresse ; exécutions de node et de git seulement. Second lancement : aucun nom |
| Y9 | miroir égal à celui de Y6 (N) |
| Y7 | code non nul, « Integrity check failed for "@colors/colors" » |
| Y8 | `closure fetch` actuel : code non nul, « yarn.lock does not match package.json » |
| Y10 | code non nul, 0 archive dans le cache |
| Y11 | aucun canari ; issue de yarn N. Hypothèse à falsifier : yarn 1 prend le parent pour racine d'espaces de travail, et la commande échoue ou vise le verrou du parent |
| T11 | sans `--no-default-rc` ni `YARN_IGNORE_PATH` : canari `yarn-path` du parent écrit |

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-11T18:12:01Z)

Mesures qui les fondent : [verdicts-yarn1-binaire.md](verdicts-yarn1-binaire.md) (Y14, Y16, Y11, Y15, Y13, Y17).

- **Dépendances git : « closure clone (Reco.) »**. Le vrai git, lancé par closure, clone le dépôt, crochets coupés et commit
  prouvé. closure place `git archive` du commit dans le miroir, sous le nom que lit yarn (`<basename>-<commit>`). yarn ne lance
  jamais git au téléchargement. Prix accepté : pour un dépôt à `prepare`, le paquet est le dépôt brut au commit, pas le
  résultat de `prepare` puis `yarn pack` (N).
- **Porte des parents : « Refuser l'ancêtre (Reco.) »**. Refus avant yarn dès qu'un dossier ancêtre de la copie porte un
  `package.json` ou un `yarn.json` avec une clé `workspaces`, quel que soit le motif. Prix accepté : une sortie placée sous un
  monorepo à `workspaces` est refusée, même quand le motif ne couvre pas la copie. Le remède est de placer la sortie ailleurs.
- **Forme de sortie (D3) : « Forme actuelle (Reco.) »**. yarn télécharge, puis closure contrôle chaque archive du miroir de yarn
  contre le verrou et la remet dans sa forme actuelle (`deps/npm`, `deps/npm-url`, `deps/git` ; verrou réécrit par `inject`),
  dans `closure fetch` comme dans la façade. Prix accepté : pas d'égalité au fichier avec `deps/yarn-classic` de Hermeto (N).

## Conception à sec (relevé `date -u` : 2026-12-11T18:12:46Z), avant les tests et le code

Elle remplace la section 2 du cadrage, d'après les mesures et les trois décisions. Elle vaut pour un paquet `yarn` dont le
`yarn.lock` est un verrou v1, dans `closure fetch` comme dans la façade, qui passe par le même cœur (`closure.Fetch`).

1. **Partage des entrées** (marquées `Yarn1` par le lecteur, comme `Pnpm`) :
   - registre et URL `https` : téléchargés par yarn ;
   - git : clonées par closure comme aujourd'hui (`deps/git`). closure place ensuite, dans le miroir de yarn, `git archive
     --format=tar` du commit (sans préfixe, non compressé, crochets coupés, environnement vidé), sous
     `<basename du chemin de l'URL>-<commit>`, le nom que lit yarn (Y16) ;
   - `file:`, `link:` et espaces de travail : contrôlés dans les sources comme aujourd'hui.
2. **Portes avant yarn**. Tout refus arrête le paquet entier, avant tout lancement de yarn :
   - refus actuels de la lecture : descripteur en double, verrou en retard sur `package.json` ;
   - `resolved` du registre : `https` sur `registry.yarnpkg.com` ou `registry.npmjs.org`, chemin du registre ;
   - URL : contrôle de l'URL de npm (`https`, port 443, sans identifiants), puis règle du complément relu pour une entrée à sha1
     seul, comme aujourd'hui ;
   - toute autre forme est refusée ;
   - **ancêtre** : refus dès qu'un dossier ancêtre de la copie (de son parent jusqu'à `/`) porte un `package.json` ou un
     `yarn.json` avec une clé `workspaces` (décision « Refuser l'ancêtre »).
3. **Copie jetable** sous `<sortie>/.tmp-yarn1` (0700) :
   - le dossier du paquet, sans `node_modules`, `.yarnrc`, `.yarnrc.yml`, `.npmrc` ni `.yarn/` ;
   - les `scripts` retirés de chaque `package.json` (`StripScripts`) ;
   - le miroir est créé d'avance (Y9b), et l'archive git y est placée avant yarn.
4. **Lancement** : un seul (Y9b). `<node> <corepack.js> yarn@1.22.22 install --disable-pnp --ignore-engines --no-default-rc
   --non-interactive --frozen-lockfile --ignore-scripts --cache-folder <tmp>/cache`, dans la copie, stdin sur `/dev/null`,
   1800 s au plus.
   - node est celui de `FindNode`. corepack vient de `CLOSURE_COREPACK` (chemin absolu de `corepack.js`), ou de
     `<préfixe de node>/lib/node_modules/corepack/dist/corepack.js`.
   - Avant, `yarn@1.22.22 --version` doit rendre `1.22.22`, sinon tous les paquets yarn 1 sont refusés avec la raison. Un
     `COREPACK_HOME` sans yarn 1.22.22 donne ce refus (corepack sans réseau).
5. **Environnement entier** (rien d'autre de l'appelant) :
   - `PATH` = dossier de node seul : yarn ne lance plus git ;
   - `HOME` neuf ;
   - `COREPACK_HOME` : celui de l'appelant, sinon `<HOME de l'appelant>/.cache/node/corepack`, le défaut de corepack ;
   - `COREPACK_ENABLE_NETWORK=0`, `COREPACK_ENABLE_PROJECT_SPEC=0`, `COREPACK_ENABLE_DOWNLOAD_PROMPT=0`, `COREPACK_ENV_FILE=0` ;
   - `YARN_IGNORE_PATH=true`, `YARN_IGNORE_SCRIPTS=true`, `YARN_CACHE_FOLDER` (le même que `--cache-folder`),
     `YARN_YARN_OFFLINE_MIRROR`, `YARN_YARN_OFFLINE_MIRROR_PRUNING=false`, `YARN_NETWORK_TIMEOUT=600000` ;
   - `NODE_USE_SYSTEM_CA=1` et `SSL_CERT_FILE` de l'appelant s'il est posé.
6. **Contrôle après yarn**, tout ou rien pour le paquet :
   - le `yarn.lock` de la copie est inchangé (octet pour octet) ;
   - chaque fichier du miroir répond à une seule entrée attendue, sinon refus :
     - registre : par `digest.Verify` contre les empreintes du verrou (sha512 de l'`integrity`, ou sha1) ;
     - URL : sha1 du fragment, plus le sha256 du complément ;
     - git : octet pour octet égal à l'archive placée par closure ;
   - toute entrée attendue absente du miroir fait refuser le paquet ;
   - puis chaque archive est écrite là où closure l'écrit aujourd'hui (`npmPlace` : `deps/npm/<nom>/-/<fichier>`,
     `deps/npm-url/…`), avec la même adresse, la même preuve et les mêmes PURL. La forme de sortie, `inject` et la pièce E ne
     changent pas (décision « Forme actuelle »).
7. **Sans changement** : aucun mandataire pour yarn 1, comme Hermeto ; `--cache` n'est pas lu pour les entrées de yarn 1 ;
   `.tmp-yarn1` est effacé après le lancement.
8. **Correction jointe** : le refus d'une invocation de `gem` (`gem.go`:438) nommera toutes les gems de l'invocation, pas la
   seule première (« Laisser nommé », bundler).

**Choix de session, à valider avec le chapitre** :
- yarn 1.22.22 exactement, par `corepack yarn@1.22.22` explicite ;
- les quatre `COREPACK_*` forcés ;
- `YARN_CACHE_FOLDER` en plus de `--cache-folder` ;
- `YARN_IGNORE_SCRIPTS` en plus du drapeau ;
- un seul lancement ;
- `COREPACK_HOME` de l'appelant, ou son défaut ;
- `PATH` sans git.

**Restes nommés prévus** :
- yarn suit les redirections (Y12 : `github.com` vers `codeload.github.com`) hors de la liste revue ;
- à la construction, une dépendance git à `prepare` servie par la forme actuelle serait clonée par yarn, avec son installation
  imbriquée (N) ;
- l'égalité au fichier avec Hermeto n'est pas mesurée ;
- yarn 2+ face à un `package.json` parent (N) ;
- le défaut de boucle de `yarn_hotes.py`.

### Additif à la conception après relecture (relevé `date -u` : 2026-12-11T18:16:44Z), avant les tests

1. **Collisions et alias** :
   - les entrées attendues sont dédupliquées par adresse et empreintes. Un alias npm (`rightpad@npm:leftpad`), qui donne deux
     blocs avec le même `resolved`, attend un seul fichier ;
   - deux adresses différentes qui donnent le même nom de miroir sont refusées **avant** yarn. Le nom vient de
     `getTarballMirrorPath` (`cli.js`:63411 pour le registre et les URL, 89731 pour git), dérivé du source BSD de yarn ;
   - Hermeto refuse de même après yarn, sauf alias (`yarn_classic/main.py`:250 et suivantes).
2. **Registre à sha1 seul** (verrou sans `integrity`) : aucune preuve plus faible qu'aujourd'hui. `launch` fusionne le
   complément relu, puis le contrôle du miroir passe par `digest.Verify`, qui exige une empreinte forte (`digest.go`:113-140).
   Sans complément, l'entrée est refusée, comme une URL à sha1 seul.
3. **Liste revue** : chaque `resolved` du registre et d'URL passe `f.Net.Check` avant yarn, comme pour gem. C'est la porte du
   client de closure, qui ne télécharge plus.
4. **Périmètre de la copie**, modèle de `makeNpmCopy` du chapitre npm : sous `<sortie>/.tmp-yarn1/src`, à leur place relative à
   la racine des sources, on copie :
   - le `package.json` (sans `scripts`) et le `yarn.lock` du paquet ;
   - le `package.json` (sans `scripts`) de chaque espace de travail et de chaque dossier local (`file:` ou `link:` vers un
     dossier) ;
   - les archives des entrées `file:`.
   Ces chemins sont déjà contrôlés dans les sources (`before.go`:135-143). Un `../` depuis la copie retombe donc dans
   `.tmp-yarn1/src`. Rien d'autre des sources n'est copié.
5. **Paquet sans entrée pour yarn** (verrou vide, ou seulement `file:`, `link:` et espaces de travail) : yarn n'est pas lancé,
   et node et corepack ne sont pas exigés. Le contrôle reste celui d'aujourd'hui. Cela concerne `yarn_classic_corepack_ignored`,
   `yarn_classic_lifecycle_scripts` et `yarn_classic_yarn_path_ignored`.
6. **Sonde `--version`** : même environnement entier, dans un dossier neuf et vide, après la porte de l'ancêtre.
7. **Ancêtres** : ils sont calculés sur le chemin résolu de la copie, liens suivis, car yarn part de son dossier courant réel.
   Le refus nomme le fichier ancêtre et dit le remède : placer la sortie hors de ce dossier. Prix en plus : une sortie de la
   façade placée dans le dépôt d'un monorepo à `workspaces` est refusée.
8. **Prix en plus** : `yarn install` extrait aussi `node_modules` dans la copie, alors que seul le miroir sert.
9. **Contrôle après yarn sans témoin de bout en bout** : yarn refuse lui-même une archive altérée avant ce contrôle (Y7). Un
   témoin de banc passera par `CLOSURE_COREPACK`, vers une enveloppe qui lance le vrai corepack puis altère le miroir. Il est
   prévu au banc du chapitre.

## Code et essai (2026-12-11, binaire `1255aa6604729c5b`, `go test ./...` vert)

Code : `fermeture/internal/closure/yarn1.go`, branché dans `one()` (`closure.go`) et `Fetch` (`fetch.go`). Le champ `Yarn1` de
`common.Entry` est posé par le lecteur. `gemFailLabel` remplace le libellé de `gem.go`:438. Il n'y a pas de test de `Fetch` de
bout en bout pour yarn 1 (`testYarn1Runner` est prévu, non employé) : les bancs le couvrent.

Essai à la main (relevés `date -u` : 18:23:10Z à 18:23:11Z et suivants), `closure fetch` sur `yarn_classic_e2e`, node 22.22.0 et
`COREPACK_HOME` des outils, complément de l'URL camelcase :

| Cas | Mesure |
|---|---|
| vrai réseau | code 0 ; « yarn 1: ., yarn 1.22.22 by corepack, 53 archives for yarn » ; 54 fichiers (52 `npm`, 1 `npm-url`, 1 `git`), 59 composants, 70 arêtes, 0 refus ; `.tmp-yarn1` effacé ; aucun `/tmp/.yarn*` |
| sortie sous un `package.json` à `workspaces` (`["autre/*"]`) | code 2 ; paquet refusé : « … declares workspaces: yarn would take … as the root of the project (decision « Refuser l'ancêtre »); place the output outside it » |
| `COREPACK_HOME` vide | code 2 ; paquet refusé : « yarn 1: corepack gave version "Network access disabled by the environment; can't reach https://registry.yarnpkg.com/yarn/-/yarn-1.22.22.tgz", 1.22.22 expected … » |

**Reste nommé** : en échec, corepack laisse un dossier temporaire vide dans le `COREPACK_HOME` donné
(`v1/corepack-<pid>-<hasard>`).

**Reste nommé** : un même paquet présent dans un `package-lock` (entrée `Flat`) et dans un `yarn.lock` v1 de la même requête,
à la même adresse, fusionné en une entrée, ferait refuser le paquet yarn 1 (l'entrée lancée n'est pas `IsYarn1ByYarn`). Les
adresses diffèrent dans le cas courant (`registry.npmjs.org` contre `registry.yarnpkg.com`). N.

## Bancs adaptés et prédictions du rejeu 39 (relevé `date -u` : 2026-12-11T18:25:27Z), avant le rejeu

### Bancs (relevé des usages de yarn 1)

- `diff_fermetures.py` : inchangé. Il donne déjà node et `COREPACK_HOME` des outils à tout paquet `yarn` (l. 204-206), et ce
  cache porte maintenant yarn 1.22.22.
- `file_racine.sh` et `local_racine.sh` : inchangés. Leurs cas yarn 1 n'ont que des entrées locales : yarn n'est pas lancé
  (additif, point 5).
- `chemins_file.sh` : inchangé. Sous `unshare -rn`, le clone git échoue avant yarn, et le paquet est refusé sans refus de chemin.
- `pieces_e.sh` : `COREPACK_HOME` des outils donné au `closure fetch` de yarn 1 (`rejeu_final.sh` met déjà le node de mise en
  tête du `PATH`).
- `yarn1_closure.sh` (nouveau, branché après `yarn_nom.sh`) : YC1 à YC8 sur le binaire.

### Prédictions (lignes touchées ; le reste égal au rejeu 38, à ses aléas connus près)

- **Tests** : `go test ./...` vert.
- **Fermetures** (`diff_fermetures`) : les trois scénarios yarn 1 restent égaux à l'oracle (`yarn_classic_e2e` téléchargé par
  yarn au lieu du cache, mêmes octets) ; bilan inchangé.
- **Pièce E, yarn 1** : « yarn_classic_e2e installé (51 paquets) » et « refus : Integrity check failed », inchangés.
- **chemins_file, file_racine, local_racine** : lignes yarn 1 inchangées (4, 8 et 2 OK).
- **Libellé de gem** : X5 `redirige` et `sans-repli` disent « gem fetch failed for the invocation of action_text-trix-2.1.19.gem,
  … and N more » au lieu du seul premier fichier. MT-sans et MT-faux (première invocation à une gem) restent « gem fetch failed for
  action_text-trix-2.1.19.gem ».
- **yarn1_closure** :

| Cas | Prédiction |
|---|---|
| YC1 | code 0 ; « 54 files, … 0 refused » ; `deps` : 1 `git`, 52 `npm`, 1 `npm-url` ; ligne « yarn 1: ., yarn 1.22.22 by corepack, 53 archives for yarn » |
| YC2 | `fetch-deps` code 0, mêmes `deps` ; `generate-env` et `inject-files` code 0 ; construction code 0, 51 paquets dans `node_modules` |
| YC3 | code non nul ; refus « declares workspaces … Refuser l'ancêtre » |
| YC4 | code non nul ; refus « corepack gave version … 1.22.22 expected » |
| YC5 | code non nul ; refus « ansi-align-3.0.1.tgz … sha512 digest mismatch » |
| YC6 | code non nul ; refus « unexpected file 'intrus-1.0.0.tgz' in yarn's mirror » |
| YC7 | code non nul ; refus « fecha.git-… differs from closure's archive of the commit » |
| YC8 | code non nul ; refus « yarn changed the yarn.lock of its copy » |
| fin | 0 `/tmp/.yarn*` ; 0 `.tmp-yarn1` restant |

- **Rejeu** : code de fin comme au rejeu 38 ; durée entre 60 et 85 min (71 min 57 s au rejeu 38, écart non attribué ; ce
  chapitre ajoute moins d'une minute).
