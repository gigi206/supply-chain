# Jalon B27 : le wasm compilé en amont, témoin d'exécution et inventaire (prédictions)

Écrites le 28/11/2026, à partir de 09:15:55Z, avant le témoin. Règle du propriétaire, du 28/11 : « Oui tout wasm ». Tout wasm compilé en amont, même porté par du JS, compte comme du code natif. Il doit être recompilé par Nix ou retiré.

## Ce qu'on sait déjà (B25)

Du wasm compilé en amont est présent à cinq endroits :
- **vite 8.2.2 :** il est dans `dist/node/chunks/build.js` et `node.js`, et vite échoue quand on le casse ;
- **`es-module-lexer` 2.3.2, `undici` 7.27.0, `@vitest/mocker` 4.1.11 :** du wasm en base64, dans le cache yarn ;
- **yarn.js 4.18.0 :** un module issu d'emscripten, libzip d'après les mentions, chargé par `WebAssembly.Module` ;
- **le binaire `node` 24.22.3 du cache :** 3 en-têtes wasm (`internal/deps/amaro` et `internal/deps/undici/undici`) ;
- **`fsevents` :** un Mach-O universel, pas du wasm, mais un binaire présent dans le store.

## Le témoin

`temoinWasm` ([b27/flake.nix](../b27/flake.nix)) précharge par `NODE_OPTIONS` un script qui enveloppe `WebAssembly.compile`, `instantiate`, `Module`, `compileStreaming` et `instantiateStreaming`. Pour chaque module, il consigne le sha256, la taille, le processus et la pile d'appel. Il tourne sur le `yarn install` hors ligne et sur le `vite build` de l'interface, avec les deux liaisons de B25.

**Limite écrite d'avance :** un module interne de Node qui aurait capturé `WebAssembly` avant le préchargement n'est pas vu. Pour Node, le critère sera donc l'absence d'en-tête wasm dans le binaire reconstruit.

## Prédictions

| N° | Prédiction |
|---|---|
| W0 | Le témoin est chargé : `WebAssembly.compile` est enveloppé dans le processus de contrôle |
| W1 | `yarn install` compile **au moins un** module, venu de `yarn.js` (pile dans `yarn.js`) |
| W2 | `vite build` compile **au moins un** module, venu de `vite/dist/node/chunks/` (es-module-lexer) |
| W3 | Ni `undici` ni `@vitest/mocker` ne compilent de module pendant ces deux étapes |
| W4 | Avec le témoin, la sortie est égale à `webui` de B25 |

**Après le témoin :** pour chaque élément, je choisirai la voie la moins chère entre retirer, remplacer et recompiler, et je la justifierai par écrit dans les résultats, avant toute construction. Avant de recompiler quoi que ce soit en wasm, je mesurerai à sec la chaîne C vers wasm et je lirai sa fermeture.

**Ce que B27 ne fait pas :** rien sur le cluster ; la chaîne Rust reste celle de B26.
