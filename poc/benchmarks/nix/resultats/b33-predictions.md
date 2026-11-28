# Jalon B33 : traefik complet, entièrement compilé par Nix (prédictions)

Écrites le 28/11/2026, avant la construction, pendant la suite B32 (maillons 1.92 à 1.96). C'est la forme livrée choisie par le propriétaire (« l'application complète entièrement compilée par nix »), sous sa règle « Oui tout wasm ».

## Recette

[b33/flake.nix](../b33/flake.nix) : celle de B32, plus les éléments suivants.
- **`rustPlatform196`**, notre plateforme Rust 1.96, issue de mrustc. `fetchCargoVendor` y reçoit **son** cargo (`make-rust-platform.nix` : `inherit cargo`), et non celui de nixpkgs.
- **`liaisonRolldownFinale` et `liaisonLightningcssFinale` :** les recettes de B25, sur `rustPlatform196`, avec `auditable = false`. Les recettes de B25 sont devenues des fonctions sans changer leurs dérivations (mêmes `.drv`).
- **`webuiFinale` :** les `node_modules` nettoyés de B29, le Node sans wasm d'amont de B30, ces liaisons, puis `vite build`.
- **`traefikFinal` :** la recette de B21 (Go 1.26.11 amorcé depuis hex0), avec `webui/static` rempli par `webuiFinale`.
- **`imageFinale` :** l'image de B22 (non root 65532, binaire en `Entrypoint`), avec `traefikFinal`.

**Lu dans la fermeture des dérivations de `imageFinale`, avant lancement :**
- 2 050 chemins ;
- **0** graine Rust (`rust-*-x86_64-unknown-linux-gnu`, `rustc-bootstrap`, `cargo-bootstrap`) ; les seuls rustc et cargo sont ceux de la chaîne, de `rustc-1.90.0-src` à `rustc-1.96.1` et `cargo-1.96.1` ;
- 0 `nodejs-slim-24.22.3` (le Node à wasm d'amont du cache), 0 `yarn.js`, 0 cache yarn, 0 `cargo-auditable`, 0 Go binaire d'amorçage ;
- **1** `hex0-seed`.

## Prédictions

| N° | Prédiction |
|---|---|
| F1 | `cargoHash` de B25 accepté par les FOD de récupération des crates, faites cette fois par **notre** cargo 1.96 : même contenu |
| F2 | Les deux liaisons se construisent avec rustc 1.96.1 |
| F3 | `webuiFinale` redonne les 3 fichiers **identiques** à l'archive de release : la sortie ne dépend pas du compilateur Rust de la liaison (B25 : rustc 1.97 à graine) |
| F4 | `traefikFinal` se construit. `/dashboard/` répond 200 sans `api.dashboard=false`, avec 0 ERR au journal, dans l'image `imageFinale`, sous podman sans root (UID 65532, sans capacités, lecture seule) |
| F5 | La fermeture d'**exécution** de l'image ne contient ni rustc, ni cargo, ni Node, ni graine : traefik est statique |
| F6 | Le témoin de B27, appliqué à `webuiFinale`, relève 1 seul module wasm, le nôtre (`6adb8ccc…`) |

**Ce que B33 ne fait pas :** ni publication, ni signature, ni pod sur le cluster. Ce sont les étapes suivantes, sur accord.
