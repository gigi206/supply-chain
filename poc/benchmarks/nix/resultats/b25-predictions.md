# Jalon B25 : contrôle intermédiaire, interface de traefik par vite avec liaisons Rust compilées (prédictions)

Écrites le 27/11/2026, à partir de 20:45:33Z, avant toute construction. Choix du propriétaire : « A » (voie A de B24, prix accepté : exception de périmètre pour des recettes de compilateur, constructions longues de durée inconnue, définition de « entièrement » de B15, non contredite).

**Ce que B25 n'est pas :** la construction finale. Le rustc est celui de nixpkgs, `rust_1_97`, amorcé par la graine binaire `rust-1.97.1-x86_64-unknown-linux-gnu.tar.gz` de `static.rust-lang.org`. C'est un **contrôle intermédiaire**, comme B6 pour Go. Il éprouve la recette de l'interface et fournit les octets attendus. La chaîne depuis mrustc viendra ensuite.

## Recette

Recette : [b25/flake.nix](../b25/flake.nix). C'est celle de B22, plus les éléments suivants.
- **`rustc`, `rustPlatform` :** `rust_1_97` de nixpkgs. La 1.95 par défaut ne suffit pas, puisque `oxc` 0.147.0 exige 1.96.0.
- **`liaisonRolldown` :** la crate `rolldown_binding` (`cdylib`) au tag `v1.2.6`, par `cargo build -p` seul, sans pnpm ni `@napi-rs/cli`.
- **`liaisonLightningcss` :** la crate `lightningcss_node` (`cdylib`) au tag `v1.33.0`.
- **`yarnJs` :** le fichier que corepack vérifie. D'après `sources/corepackUtils.ts`, c'est le sha512 de `yarn.js` téléchargé depuis `repo.yarnpkg.com`, et l'empreinte est celle du champ `packageManager`.
  - C'est du JS empaqueté par yarn. Le traiter comme une source est une **application nouvelle** de la définition de B15 : en B15, il s'agissait d'archives du registre npm.
  - Je n'utilise pas le `yarn-berry` de nixpkgs. Son récupérateur est en Rust. Et le cache vendu du dépôt `berry` 4.18.0 contient les binaires de `esbuild` et `esbuild-wasm`, que `packages/yarnpkg-builder/package.json` déclare (`"esbuild": "npm:esbuild-wasm@^0.23.0"`). Que la construction de nixpkgs les exécute, je l'ai lu sur cette seule ligne, sans le mesurer.
- **`cacheYarn` :** une FOD qui ne contient que le dossier de cache de yarn (archives zip), sans `node_modules`.
  - `supportedArchitectures` y vaut `os: []`, `cpu: []` et `libc: []`.
  - D'après `structUtils.isPackageCompatible` de yarn 4.18.0, un tableau vide rend faux pour toute condition. Les 47 paquets conditionnels du verrou, tous natifs et tous sans checksum, ne sont donc ni récupérés ni installés.
- **`webui` :** `yarn install` hors ligne depuis ce cache, puis `yarn build` (`vite build`).
  - La liaison de rolldown est donnée par `NAPI_RS_NATIVE_LIBRARY_PATH`. Celle de lightningcss est copiée en `node_modules/lightningcss/lightningcss.linux-x64-gnu.node`, d'après `node/index.js` du dépôt.
  - Le journal relit le chargeur installé.
- **`temoinSansRolldown`, `temoinSansLightningcss` :** la même construction sans l'une des liaisons. Ces dérivations réussissent si vite échoue.
- **`traefikComplet` :** la recette de B21, avec `webui/static` rempli par notre interface à la place du garde.

**Ce qui diffère du runner de Traefik**, à garder en tête si la comparaison échoue :
- Node 24.22.3 au lieu de 24.21.0 (`.nvmrc`) ;
- le bac à sable et les chemins `/build` ;
- pas de variable `CI`, et `HOME` dans le dossier temporaire ;
- Traefik lançait aussi `tsc` et `lint` avant `build`, que je ne lance pas ;
- `npm i -g corepack` et `safe-chain` de leur flux sont absents ;
- les liaisons ne sortent pas de la CI de rolldown ni de lightningcss : c'est notre rustc qui les compile.

## Lancement

Le banc est le store neuf `~/.cache/supply-chain-poc/nix-b25/racine`, dont le seul substitut est `cache-openbao`. Le bac à sable est actif et le dossier de construction est sur disque.
- **rustc :** la construction, longue, passe par `systemd-run --user`.
- **Pendant ce temps,** les parties sans Rust : `yarnJs` et `cacheYarn`.
- **Empreintes :** les FOD à empreinte inconnue (`cargoHash` des deux liaisons, `cacheYarn`) sont épinglées sur la valeur mesurée à leur premier écart, comme T3 de B21.
- **Provenance :** pas de passage par `b17.sh` ni de provenance. B25 n'est pas une construction publiable.

## Prédictions

| N° | Prédiction |
|---|---|
| R1 | rustc 1.97.1 se construit dans le store neuf, avec les 59 dérivations de la mesure à sec, dont `llvm-22.1.8`, la graine `rust-1.97.1-x86_64-unknown-linux-gnu.tar.gz`, `rustc-bootstrap-1.97.1` et `rustc-1.97.1`. Aucune durée prédite |
| R2 | `yarnJs` est accepté : le fichier de `repo.yarnpkg.com` a le sha512 du champ `packageManager` |
| R3 | `cacheYarn` se construit. Son empreinte, mesurée au premier passage, est redonnée par `nix build --rebuild` |
| R4 | Dans `cacheYarn` : 0 des 47 noms conditionnels, et 0 fichier ELF, PE, Mach-O ou wasm, à la lecture des octets magiques dans chaque zip extrait. Le nombre d'archives est entre 600 et 700 |
| R5 | Dans le JS de `cacheYarn`, la chaîne `AGFzbQ` (en-tête wasm en base64) apparaît **au moins une fois**, sans doute dans `es-module-lexer` et dans `undici`, présents au verrou. Chaque fichier est listé. Ce serait du wasm compilé en amont, caché dans du JS : V1 ne pouvait pas le voir |
| R6 | Les deux liaisons se construisent avec `rust_1_97`, après réépinglage de leur `cargoHash`. Chaque `.node` est un ELF partagé x86-64. Celui de lightningcss porte le drapeau `NODELETE` (`-z nodelete`, venu de son `.cargo/config.toml`) |
| R7 | `webui` se construit. Le journal indique 0 fichier `.node` installé par yarn avant que nous posions les nôtres |
| R8 | `temoinSansRolldown` : vite échoue. `temoinSansLightningcss` : **je ne prédis pas** l'issue, puisque l'interface n'a pas de CSS (B23). Si vite réussit sans lightningcss, cette liaison n'est pas chargée, et il ne reste qu'un natif à compiler |
| R9 | Comparaison à `webui/static` de l'archive, par étages : (a) les 23 copies de `webui/public` sont identiques (sinon le banc est faux) ; (b) les noms des deux fichiers à empreinte (`index-DTNwt7ba.js`, `scriptVerificationWorker-C9wwA5Qa.js`) ; (c) `cmp` des 3 fichiers compilés. **Issue ouverte :** je ne prédis pas l'égalité à l'octet |
| R10 | `traefikComplet` se construit. Avec `--api.insecure=true` et **sans** `api.dashboard=false`, `/dashboard/` répond 200 et le journal porte 0 ERR, sous podman sans root comme en B22 |
| R11 | `nix build --rebuild` de `webui` rend une sortie identique |

## Additif du 27/11/2026 (avant le témoin) : wasm en base64 dans le JS

La lecture de `cacheYarn` (`b25-cache-lecture.log`, de 20:48:05Z à 20:49:59Z) trouve `AGFzbQ` dans 9 fichiers de 4 paquets. Parmi eux, `vite` 8.2.2 lui-même (`dist/node/chunks/build.js` et `node.js`). Elle trouve aussi `fsevents.node` (macOS), présent parce que l'entrée de base de `fsevents` n'a pas de condition au verrou.

| N° | Prédiction |
|---|---|
| R12 | `temoinSansWasm` : la construction de l'interface, avec les deux liaisons, après remplacement de `AGFzbQ` par `AAAAAA` dans tout `node_modules`. **Je ne prédis pas l'issue.** Si vite réussit et rend les mêmes octets que `webui`, ce wasm n'est pas exécuté pendant la construction. S'il échoue, du wasm compilé en amont est exécuté, et il faudra le reconstruire ou le prouver équivalent |

**Ce que B25 ne fait pas :** ni chaîne mrustc, ni image, ni publication, ni signature, ni rien sur le cluster.

**Point ouvert, non bloquant :** `rust_1_97` utilise LLVM 22.1.8, et la 1.95 utilise 21.1.8. Le LLVM construit ici ne servira à la chaîne finale que si elle s'arrête à 1.97, soit 7 versions après 1.90, et non à 1.96.
