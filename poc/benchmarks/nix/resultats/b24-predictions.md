# Jalon B24 : inventaire à sec de l'interface de traefik compilée par Nix (prédictions)

Écrites le 27/11/2026, à partir de 20:22:33Z, avant les mesures ci-dessous. Choix du propriétaire, en réponse à la question sur la forme livrée : « je veux l'application complète entièrement compilée par nix » (forme 3).

**Ce que B24 fait :** des lectures, des évaluations, des mesures à sec et des téléchargements de sources par FOD. Rien n'est construit, et rien ne touche le cluster. Le but est de chiffrer les voies possibles avant que le propriétaire en choisisse une.

## Définition retenue de « entièrement », à confirmer par le propriétaire

C'est celle de B15 :
- les archives du registre npm (du JS, souvent déjà transpilé ou empaqueté) comptent comme sources ;
- seul le code natif (ELF, `.node`, wasm) doit être compilé par Nix.

Une lecture plus stricte voudrait que chaque paquet npm soit reconstruit depuis son dépôt. Ce serait un tout autre chantier, que B24 ne chiffre pas.

## Lu avant les prédictions (orientation)

- **Construction de l'interface :** le build de Traefik (`template-webui.yaml`) lance `yarn install`, `tsc`, `lint` puis `yarn build`, et `build` vaut `vite build`. `tsc`, `lint` et `vitest` sont des contrôles : seul `vite build` produit `webui/static`.
- **Dépendances :** `webui/yarn.lock` (yarn 4.18.0, `nodeLinker: node-modules`, `enableScripts: false`) a 732 entrées. Il contient les liaisons natives de rolldown 1.2.6, de lightningcss 1.33.0 et de `@unrs/resolver` 1.11.1, pour toutes les plateformes. `.nvmrc` demande Node 24.21.0.
- **Versions dans nixpkgs `0dc498bf`, sous la surcouche de B19 :** `nodejs_24` 24.22.3, `esbuild` 0.27.2 (Go), `rustc` 1.95.0. La recette `rolldown` y est en 1.0.0-rc.12.
- **Rust depuis les sources :** `mrustc-bootstrap` vise rustc 1.54 et porte `broken = true`. Son commentaire dit que mrustc irait jusqu'à 1.74, mais qu'il faudrait LLVM 17, retiré, et « dessiner le reste de la chouette » jusqu'à la version de nixpkgs. Le nixpkgs épinglé a LLVM 18 à 24.
- **yarn-berry de nixpkgs :** `yarn-berry` 4.14.1 est construit par `yarn` depuis le dépôt `berry`. Son récupérateur de dépendances, `yarn-berry-fetcher` 1.3.2, est un programme Rust (`rustPlatform.buildRustPackage`) : c'est le piège de `prefetch-npm-deps` en B15.
- **Constructions propres à vite dans `webui/src`** (hors tests) :
  - `import.meta.env` (`NODE_ENV`, `MODE`, `VITE_APP_BASE_URL`, `VITE_APP_BASE_API_URL`) ;
  - un worker par `new Worker(new URL('./scriptVerificationWorker.ts', import.meta.url), { type: 'module' })` ;
  - plus, pour vite lui-même, `index.html` comme point d'entrée et la copie de `public/`.

## Deux voies à chiffrer

- **Voie A, l'outillage de Traefik :** `vite build` avec rolldown et lightningcss compilés par Nix. Il faut un rustc, donc soit la graine binaire de nixpkgs, que la règle du 26/11 exclut, soit une chaîne mrustc depuis les sources. Test possible : comparer nos 3 fichiers compilés à ceux de l'archive de release (B23).
- **Voie B, un autre outil :** empaqueter l'interface avec esbuild, écrit en Go et donc compilable par notre Go amorcé depuis hex0. Ce serait notre construction de leur interface, à revalider à chaque version. Elle ne pourra jamais être comparée à l'archive à l'octet près.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| V1 | La fermeture de `vite build` dans `yarn.lock` (vite 8.2.2, `@vitejs/plugin-react` et les dépendances importées par `webui/src` hors tests) contient, pour `linux-x64-gnu`, exactement deux paquets natifs : `@rolldown/binding-linux-x64-gnu` et `lightningcss-linux-x64-gnu`. `@unrs/resolver` n'y est pas (il vient d'eslint), ni esbuild, ni `@parcel/watcher`. La lecture porte sur les noms : elle ne voit pas un wasm caché dans une archive JS | [b24-inventaire.log](b24-inventaire.log) |
| V2 | Node 24.22.3, sous la surcouche de B19, dans un store neuf dont le seul substitut est `cache-openbao` : moins de 40 dérivations à construire. Le motif de T14, appliqué aux noms de la fermeture de ses dérivations, ne trouve aucun nom Rust, `bootstrap-tools`, `busybox` ni `linux-amd64` | idem |
| V3 | La fermeture des dérivations de `rustc` 1.95.0 contient une graine binaire de Rust (archive de `static.rust-lang.org`) | idem |
| V4 | mrustc v0.12.0 porte des correctifs pour rustc 1.54 et 1.74, et pour aucune version plus récente | idem |
| V5 | Le `rust-version` (ou `rust-toolchain`) de rolldown 1.2.6 et celui de lightningcss 1.33.0 demandent un Rust stable d'au moins 1.80. Je ne prédis pas si rolldown demande un Rust nightly | idem |
| V6 | De 1.74 à la plus haute de ces deux exigences, la chaîne compte plus de 5 versions de rustc, chacune construite par la précédente (règle de rustc, lue) | idem |
| V7 | esbuild 0.27.2 sous la surcouche de B19 : au plus 4 dérivations à construire, sans aucun Go de la chaîne d'amorçage (substitué depuis `cache-openbao`) | idem |
| V8 | La chaîne de Guix (`gnu/packages/rust.scm`, lue comme source primaire par un agent de lecture web) part de mrustc et passe par chaque version de rustc | lecture rapportée dans les résultats |

**Ce que B24 ne fait pas :** ni construction, ni choix de voie, ni durée annoncée (aucune n'est mesurée).
