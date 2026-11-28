# Jalon B26 : premier maillon de la chaîne Rust sans graine, rustc 1.90.0 par mrustc (prédictions)

Écrites le 28/11/2026, à partir de 09:13:48Z, avant la construction. Suite de la voie A (« A »), après la réponse du propriétaire du 28/11 : « Oui tout wasm ».

**But :** construire rustc 1.90.0 et cargo **sans aucune graine Rust**, en partant de mrustc, un compilateur Rust écrit en C++ que compile le gcc de notre stdenv amorcé depuis hex0. C'est le maillon le plus risqué de la chaîne ; il est donc construit seul. Les maillons 1.91 à 1.96 viendront ensuite : 1.96.0 est le plus haut `rust-version` déclaré par les 352 crates vendues de rolldown (27 crates d'`oxc` 0.147.0), lu dans le store `nix-b25`.

## Recette

[b26/flake.nix](../b26/flake.nix) : celle de B25, plus le maillon. Celui-ci reprend `rust-bootstrap-1.90` de Guix (`gnu/packages/rust.scm` au commit `85be0f42`, lu en entier dans le fichier même le 28/11) :
- **mrustc :** au commit `a822472b`, avec `mrustc-patches-1.90.patch` de Guix (commit `da52863e`, identique à la branche master), puis le « snippet » de Guix : options `-g` retirées et `tar -xzf` remplacé par `-xf` dans les Makefile, `--features vendored-openssl` retiré.
- **Source de rustc 1.90.0 :** le sha256 est celui de Guix. Elle est nettoyée comme dans Guix : `src/llvm-project`, OpenSSL et jemalloc vendus, et les fichiers `.a`, `.dll`, `.exe` et `.lib` de `vendor/` sont retirés, et `tempfile` passe en `use-libc`.
- **LLVM 21.1.8 :** celui de nixpkgs, `llvmPackages_21.llvm`, qui est la même dérivation (`1yl4c6iy…`) que le LLVM de `rust_1_95`, déjà construit dans le store `nix-b25`.
- **Étapes :** celles de Guix, d'après `build-1.90.0.sh` de mrustc : `make`, `RUSTCSRC`, `LIBS`, `output/rustc`, `output/cargo`, puis la bibliothèque standard par le rustc obtenu (`run_rustc`). Le parallélisme est borné à 8.
- **Contrôle d'installation :** `rustc --version`, puis la compilation et l'exécution d'un programme.

Le store est `nix-b25`, pour réutiliser LLVM 21. La construction passe par `systemd-run --user`, sous une garde de disque ([b26-garde-disque.sh](../b26-garde-disque.sh)) qui arrête le service sous 15 G libres.

**Mesures avant lancement :**
- 57 G libres sur `/home`, 31 G de mémoire disponible ;
- à sec : 6 dérivations à construire (`rustc-1.90.0-src.tar.gz`, `rustc-1.90.0-src.tar`, `source`, `mrustc-patches-1.90.patch`, `mrustc-0.12.0-a822472b`, `rust-bootstrap-mrustc-1.90.0`) ;
- la fermeture des dérivations (1 552 chemins, un `hex0-seed`) ne contient **aucune** graine Rust : 0 `rust-*-x86_64-unknown-linux-gnu`, 0 `rustc-bootstrap` et 0 `cargo-bootstrap`.

## Prédictions

| N° | Prédiction |
|---|---|
| M1 | Les 6 dérivations de la mesure à sec sont construites, et LLVM 21.1.8 n'est pas reconstruit |
| M2 | `rust-bootstrap-mrustc-1.90.0` se construit **du premier coup**. C'est une prédiction risquée : la recette est une transcription, et elle n'a jamais tourné sous Nix. Un échec sera noté tel quel, avec sa cause, avant toute correction |
| M3 | `rustc --version` répond `rustc 1.90.0-stable-mrustc` ou une variante qui contient `1.90.0`, et le programme de contrôle s'exécute |
| M4 | La fermeture d'exécution du résultat ne contient aucune graine Rust (même motif que la fermeture des dérivations) |
| M5 | La garde de disque ne se déclenche pas : il reste plus de 15 G libres pendant toute la construction |

## Additif du 28/11/2026, 10:28:39Z : passage 2 (avant de le lancer)

Au passage 1, la garde a arrêté la construction à la dernière étape ([b26.md](b26.md)). Le passage 2 tourne avec la même recette et le même commit de flake, **seul** sur le disque, avec 50 G libres au départ et une garde abaissée à **8 G**.

| N° | Prédiction |
|---|---|
| M1b | Le passage 2 refait tout le maillon : Nix ne garde rien d'une construction interrompue |
| M2b | La construction aboutit. `rustc --version` contient `1.90.0`, et le programme de contrôle s'exécute (M3) |
| M5b | La garde ne se déclenche pas : il reste au moins 8 G libres |

## Additif du 28/11/2026, 11:09Z : passage 3 (avant de le lancer)

Au passage 2, la construction est allée au bout. La garde ne s'est pas déclenchée : il restait au moins 37 G libres. Mais la dernière étape a échoué : `error: unknown codegen option: emit-build-command`.
- **Cause, lue dans `tools/minicargo/build.cpp` :** minicargo passe `-C emit-build-command=…` dès que `MINICARGO_DEFER_CODEGEN` est posée, y compris quand il pilote le rustc obtenu, qui ne connaît pas cette option de mrustc.
- **Ma recette** posait cette variable pour tout le maillon (`env.MINICARGO_DEFER_CODEGEN`), comme le fait `build-1.90.0.sh` ; **Guix ne la pose pas.**
- **Correction :** la variable est retirée pour la seule étape `run_rustc`.

| N° | Prédiction |
|---|---|
| M2c | Le passage 3 aboutit. `rustc --version` contient `1.90.0`, et le programme de contrôle s'exécute |
| M4c | La fermeture d'exécution du résultat ne contient aucune graine Rust |
| M5c | Plus de 8 G libres pendant tout le passage |

**Aucune durée n'est prédite.** Le plafond de Guix pour ce paquet est de 36 h.

**Ce que B26 ne fait pas :** ni les maillons 1.91 et suivants, ni le wasm, ni rien sur le cluster. Pendant la construction, je prépare à sec l'inventaire du wasm (B27).
