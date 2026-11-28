# Jalon B31 : maillon rustc 1.91.1, construit par notre rustc 1.90 (prédictions)

Écrites le 28/11/2026, à partir de 13:41:50Z, avant la construction. Voie A, deuxième maillon de la chaîne Rust sans graine.

## Recette

[b31/flake.nix](../b31/flake.nix) :
- **rustc 1.91.1 :** la recette rustc de nixpkgs, celle de `rust_1_95` avec LLVM 21.1.8, surchargée :
  - version et source 1.91.1, avec le sha256 de Guix (`rust-1.91`) ;
  - le rustc et le cargo d'amorçage sont **ceux de B26** (mrustc) ;
  - aucun correctif de nixpkgs, qui sont écrits pour 1.95 ;
  - les bibliothèques `.a`, `.dll`, `.exe` et `.lib` de `vendor/` sont retirées par [b31-nettoyer-vendor.py](../b31-nettoyer-vendor.py), et leurs entrées dans `.cargo-checksum.json` aussi. C'est le « snippet » de Guix pour ces fichiers ; je ne retire pas, comme Guix, les sources C vendues (curl, zlib, etc.).
- **cargo 1.91.1 :** la recette cargo de nixpkgs, construite par le rustc et le cargo de B26, **sans `cargo-auditable`**. Sa variante d'amorçage tire le rust 1.95 à graine (B25).
- **Correction reportée :** les flakes B27 à B30 portaient une copie de B26 d'avant la correction de `MINICARGO_DEFER_CODEGEN`. B31 la reprend, et `amorce190` est bien la sortie réussie de B26 (`fcd34d9v…`). Les flakes B27 à B30 n'utilisent pas ce maillon.

**Avant lancement :**
- fermetures des dérivations de `rustc-1.91.1` et de `cargo-1.91.1` : **0** graine Rust (0 `rust-*-x86_64-unknown-linux-gnu`, 0 `rustc-bootstrap`, 0 `cargo-bootstrap`) ;
- à sec : 5 dérivations (`rustc-1.91.1-src.tar.gz`, `rust-bootstrap-mrustc-wrapper-1.90.0`, `rustc-1.91.1`, `rustc-wrapper-1.91.1`, `cargo-1.91.1`) ;
- 49 G libres.

## Prédictions

| N° | Prédiction |
|---|---|
| R1 | La source 1.91.1 est acceptée avec le sha256 de Guix |
| R2 | Le nettoyage retire **plusieurs milliers** de bibliothèques vendues, du même ordre que les 3 173 de 1.90 |
| R3 | `rustc-1.91.1` se construit du premier coup avec notre rustc 1.90. C'est une prédiction risquée : la recette de nixpkgs n'a jamais tourné avec un compilateur d'amorçage issu de mrustc, ni pour 1.91 |
| R4 | `cargo-1.91.1` se construit, ses correctifs CVE de nixpkgs compris (appliqués aux versions antérieures à 1.97) |
| R5 | `rustc --version` de 1.91.1 ne contient plus `mrustc` |
| R6 | La fermeture d'exécution de `rustc-1.91.1` ne contient aucune graine Rust |

**Aucune durée n'est prédite.** Garde de disque à 8 G.

## Additif du 28/11/2026, 14:03:22Z : passages 1 et 2, et ce qui change pour le passage 3

- **Passage 1 (13:42:12Z) :** échec en une seconde. L'enveloppe rustc de nixpkgs supprime `bin/rustdoc`, absent de la sortie de mrustc. Notre rustc est désormais passé sans cette enveloppe.
- **Passage 2 (de 13:43Z à 14:01:41Z) :**
  - le nettoyage de `vendor/` retire 3 174 bibliothèques (**R2 juste**) ;
  - le compilateur de stage1 se construit ;
  - puis la construction de rustdoc échoue sur `E0464: multiple candidates` (`thin_vec`, `pulldown_cmark`, `rustc_ast`, `rustc_driver`…). **R3 est donc fausse.**
- **Cause, lue dans la sortie de B26 :** sa bibliothèque `lib/rustlib/x86_64-unknown-linux-gnu/lib` compte 252 fichiers, dont 79 `librustc_*`, `thin_vec`, etc. Ce sont les crates internes de rustc, installées par mrustc au même endroit que std. Un rustc publié n'y a que std.
- **Passage 3 :** une copie `amorce190Propre`, qui ne garde dans cette bibliothèque que les crates nommées dans `library/Cargo.lock` de rustc 1.90 (std et ses dépendances). `librustc_driver.so` y passe dans `lib/`. B26 n'est pas reconstruit.

| N° | Prédiction |
|---|---|
| R3b | `amorce190Propre` répond `rustc 1.90.0-stable-mrustc`. Avec elle, `rustc-1.91.1` passe l'étape de rustdoc et se construit |
