# Jalon B29 : es-module-lexer recompilé, et wasm amont retiré des archives npm (prédictions)

Écrites le 28/11/2026, à partir de 09:33:33Z, avant toute construction. Règle du propriétaire : « Oui tout wasm ».

## Ce qui a été lu (après B28)

- **Le wasm exécuté par `vite build` :** c'est, au sha256 près (`04270c74…`), celui de `dist/lexer.js` d'**es-module-lexer 2.3.1**, publié sur npm. Les versions 2.3.0, 2.2.0, 2.1.0, 2.0.0 et 2.3.2 ont des empreintes différentes.
- **`src/lexer.c` au tag 2.3.1 :**
  - il inclut `stdint.h`, `stdbool.h`, `stddef.h`, `stdio.h` et `string.h` ;
  - il n'appelle de la libc que `memcmp` ;
  - la mémoire commence à `__heap_base`, et c'est le JS qui l'agrandit (`wasm.memory.grow`).
  Le JS l'instancie **sans import** (`new WebAssembly.Instance(compiled)`).
- **Construction amont :** emcc 6.0.0, `-Oz -flto --no-entry -s STANDALONE_WASM=1`, avec 26 fonctions plus `__heap_base` exportées.
- **Chaîne wasm32 de nixpkgs** (`pkgsCross.wasi32`), à sec : 22 dérivations à construire, toutes au-dessus de notre LLVM 21.1.8. Ce sont clang, lld, compiler-rt, wasi-libc 27 et libcxx 21.1.8, sans graine dans leurs noms.

## Recette

[b29/flake.nix](../b29/flake.nix) : celle de B28, plus les éléments suivants.

- **`lexerWasm` :** `lexer.c` compilé par le clang de `pkgsCross.wasi32`, avec `-Oz -flto -nostartfiles -Wl,--no-entry` et les mêmes exports. Pas d'emscripten ni de `wasm-opt`.
- **`controleLexerWasm` :** lit le module (taille, sha256, imports, exports) et l'instancie sans import.
- **`paquetsNettoyes` :** les 661 archives sont dépaquetées, puis [b29-nettoyer-wasm.py](../b29-nettoyer-wasm.py) les nettoie.
  - Chaque base64 qui commence par `AGFzbQ` est décodé. S'il s'agit d'es-module-lexer 2.3.1, il est remplacé par notre module ; sinon, par une chaîne vide.
  - Tout fichier qui commence par un en-tête wasm, ELF, PE ou Mach-O est supprimé.
  - Une lecture finale compte ce qui reste, y compris les tableaux d'octets en JS qui commencent par l'en-tête wasm.
  - Les archives d'origine (`archivesNpm`) restent dans le store, et **seule** cette dérivation les reçoit.
- **`nodeModulesNettoyes`, `webuiNettoyee`, `temoinWasmNettoyee` :** l'arbre de B28 construit à partir des paquets nettoyés, puis l'interface et le témoin.

## Prédictions

| N° | Prédiction |
|---|---|
| X1 | La chaîne wasm32 se construit (22 dérivations) |
| X2 | `lexerWasm` se construit. Le module a **0 import**, exporte les 26 fonctions, `__heap_base` et `memory`, et s'instancie sans import. Sa taille est entre 8 et 16 Ko. Son sha256 diffère de celui d'amont : l'identité à l'octet n'est pas visée |
| X3 | Le nettoyage remplace **1** base64 (vite `chunks/node.js`) et en retire au moins 8 : `loader-utils` dans vite (2), `es-module-lexer` (au moins 4), `undici` (2) et `@vitest/mocker` (1). 0 fichier supprimé. Après lui : 1 fichier avec `AGFzbQ` (le nôtre). Pour les tableaux d'octets, je ne prédis rien : c'est à mesurer |
| X4 | `webuiNettoyee` redonne les 3 fichiers identiques à l'archive. C'est la prédiction risquée de ce jalon : notre lexer doit se comporter comme celui d'amont |
| X5 | Le témoin relève 1 module à la construction, de sha256 égal au **nôtre** |
| X6 | La fermeture de `webuiNettoyee` ne contient ni `yarn.js` ni `node-modules-sans-yarn`. `archives-npm` y est, comme seule entrée de `paquetsNettoyes` |

**Ce que B29 ne fait pas :** Node (amaro, undici) et la chaîne Rust (B26, en cours). Les liaisons Rust sont encore celles du rustc à graine de B25.
