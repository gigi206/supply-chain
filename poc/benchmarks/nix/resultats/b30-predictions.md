# Jalon B30 : Node 24.22.3 sans wasm d'amont (prédictions)

Écrites le 28/11/2026, à partir de 10:30:17Z, avant toute construction. Règle du propriétaire : « Oui tout wasm ». Le binaire `node` du cache porte 3 wasm d'amont (B25) : `amaro` et les deux llhttp de son `undici` interne.

## Lu avant les prédictions

- **`configure.py` de Node 24.22.3 :**
  - `--without-amaro` (« do not install the bundled Amaro ») retire `amaro/dist/index` des modules intégrés ;
  - `--shared-builtin-undici/undici-path` remplace `deps/undici/undici.js` par un fichier externe, qui « sera utilisé au lieu de la version intégrée à l'exécution ». Le binaire ne le contient donc pas : le contrôle porte sur le binaire **et** sur ce fichier.
- **`deps/undici/undici.js` :** il porte 2 llhttp en base64 (`57184a16…`, 54 013 octets ; `2434215e…`, 54 202 octets). Ce sont ceux de `deps/undici/src/lib/llhttp/*.wasm`, et ceux du paquet npm `undici` 7.27.0 retirés en B29.
- **`deps/undici/src/build/wasm.js` :** clang `-target wasm32-unknown-wasi`, avec `-Ofast -fno-exceptions -fvisibility=hidden -mexec-model=reactor` et une édition de liens `--allow-undefined --export-dynamic --export-table --export=malloc --export=free --no-entry`. Il y a deux variantes, la seconde avec `-msimd128`. Les sources C sont `deps/llhttp/src/*.c`.
- **`nodejs-slim_24` de nixpkgs :** `doCheck = true`, donc la suite de tests de Node tourne à la construction.

## Recette

[b30/flake.nix](../b30/flake.nix) : celle de B29, plus les éléments suivants.
- **`llhttpWasm` :** les deux modules, compilés par le clang wasm32 de nixpkgs avec les options de `wasm.js`, sans `wasm-opt`.
- **`controleLlhttp` :** compare, entre l'amont et nous, les imports et les exports de chaque module.
- **`undiciJs` :** `undici.js` de Node, où [b30-undici.py](../b30-undici.py) remplace les 2 modules d'amont, reconnus par le préfixe de leur sha256, par les nôtres. Tout autre wasm fait échouer.
- **`nodeSansWasm` :** `nodejs-slim_24`, avec `--without-amaro` et `--shared-builtin-undici/undici-path=<notre undici.js>`.

**Lancement :**
- llhttp et `undici.js` tout de suite : ils sont petits.
- **Node seulement après la fin de B26**, faute de place disque pour les deux à la fois.

## Prédictions

| N° | Prédiction |
|---|---|
| N1 | Les deux llhttp se construisent. Leurs imports et exports sont **identiques**, en noms et en types, à ceux d'amont. Leur taille diffère (pas de `wasm-opt`) |
| N2 | `undiciJs` remplace exactement 2 modules, et n'en trouve aucun autre |
| N3 | `nodeSansWasm` se construit, tests de nixpkgs compris |
| N4 | Le binaire `node` reconstruit contient **0** en-tête `AGFzbQ`, ainsi que 0 `internal/deps/amaro`. Le seul wasm que Node charge est celui de notre `undici.js` |
| N5 | `fetch()` vers un serveur HTTP local, lancé par le même Node, répond (llhttp en service) |
| N6 | Avec ce Node, `webuiNettoyee` redonne les 3 fichiers identiques à l'archive |

## Additif du 28/11/2026, 11:58Z : passage 2 de `nodeSansWasm` (avant de le lancer)

Au passage 1 (de 11:10:20Z à 11:50:07Z), Node se compile et passe **5 527 tests sur 5 528**. Le seul échec est `parallel/test-debugger-probe-typescript` : il sonde un fichier `.ts`, ce qui demande amaro, retiré ici. Ce test est ajouté à la liste `CI_SKIP_TESTS` que nixpkgs passe déjà à la suite de tests. **N3 est donc fausse au passage 1.**

| N° | Prédiction |
|---|---|
| N3b | Le passage 2 aboutit, avec 0 test en échec |

**Ce que B30 ne fait pas :** la chaîne Rust (B26), ni la publication de ce Node dans le cache.
