# Jalon B28 : installer les dépendances de l'interface sans yarn (prédictions)

Écrites le 28/11/2026, à partir de 09:23:09Z, avant toute mesure. Règle du propriétaire : « Oui tout wasm ». Le témoin de B27 a montré que `yarn install` exécute un module wasm compilé par emscripten, la libzip de yarn. B28 essaie de sortir yarn de la construction.

## Méthode

[b28/flake.nix](../b28/flake.nix) : celle de B27, plus les éléments suivants.

1. **`etatYarn` (contrôle, hors de la construction livrée) :** un `yarn install` hors ligne, comme en B25. Il rend :
   - `node_modules/.yarn-state.yml`, où yarn note l'emplacement de chaque paquet ;
   - un manifeste : sha256 et chemin de chaque fichier de `node_modules`, hors `.bin` et fichiers d'état.
2. **`b28/emplacements.tsv` (donnée versée au dépôt) :** pour chaque paquet, sa résolution et ses emplacements, tirés de `.yarn-state.yml` par [b28-emplacements.py](../b28-emplacements.py).
3. **`archivesNpm` (FOD) :** curl télécharge l'archive de chaque résolution `nom@npm:version` depuis `registry.npmjs.org`. Aucun wasm n'est exécuté. L'empreinte est mesurée au premier passage, puis redonnée par `--rebuild`.
4. **`nodeModulesSansYarn` :** chaque archive est dépaquetée à chacun de ses emplacements, par `tar --strip-components=1`. Les résolutions `patch:` (correctifs intégrés à yarn) sont posées **sans** leur correctif.
5. **`comparaisonArbre` :** compare le manifeste de notre arbre à celui de yarn.
6. **`webuiSansYarn` :** les mêmes liaisons qu'en B25, puis `node node_modules/vite/bin/vite.js build`, sans yarn.
7. **`temoinWasmSansYarn` :** le témoin de B27 sur cette construction.

## Lu avant les prédictions

Au verrou, 4 résolutions sont des `patch:` intégrés à yarn : `fsevents`, `resolve` (deux versions) et `typescript`. Le contenu de ces correctifs est dans `yarn.js` ; il n'est pas lu ici.

## Prédictions

| N° | Prédiction |
|---|---|
| Y1 | `etatYarn` se construit. `.yarn-state.yml` liste entre 600 et 700 résolutions installées, `fsevents` n'en fait pas partie, et `typescript` et `resolve` y sont |
| Y2 | `archivesNpm` télécharge toutes les archives des résolutions `npm:` installées, plus celles de base de `typescript` et `resolve`. Son empreinte est redonnée par `--rebuild` |
| Y3 | Arbre identique à celui de yarn, fichier par fichier, sauf sous les emplacements de `typescript` et de `resolve` (correctifs non appliqués). Hors de ceux-là : 0 fichier différent, 0 manquant, 0 en trop |
| Y4 | La fermeture des dérivations de `webuiSansYarn` ne contient ni `yarn.js` ni `traefik-webui-cache-yarn` |
| Y5 | `webuiSansYarn` redonne `index.html`, `index-DTNwt7ba.js` et `scriptVerificationWorker-C9wwA5Qa.js`, identiques à l'archive de release : vite n'a besoin ni de `typescript` ni de `resolve` corrigés |
| Y6 | Le témoin relève 0 module à l'installation (plus de yarn) et 1 module à la construction, celui d'es-module-lexer dans vite (`04270c74…`) |

**Réserves écrites d'avance :**
- yarn reste nécessaire pour relever les emplacements à chaque nouvelle version de traefik. C'est un contrôle hors de la fermeture livrée.
- Les empreintes des archives npm sont mesurées ici, et non prises dans le verrou (qui ne contient que celles des zip de yarn). Le lien avec le verrou passe par Y3.

**Ce que B28 ne fait pas :** recompiler es-module-lexer, nettoyer le wasm non exécuté, reconstruire Node. Ce seront les jalons suivants.
