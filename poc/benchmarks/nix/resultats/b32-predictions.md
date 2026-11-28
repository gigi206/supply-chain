# Jalon B32 : maillons rustc 1.92 à 1.96, chacun construit par le précédent (prédictions)

Écrites le 28/11/2026, avant la construction, pendant que cargo 1.91.1 (B31) se construit. Voie A : la chaîne Rust sans graine jusqu'à 1.96, la version qu'exige `oxc` 0.147.0 pour rolldown 1.2.6.

## Recette

[b32/flake.nix](../b32/flake.nix) : celle de B31, plus la fonction `maillon`.
- Chaque maillon prend le rustc enveloppé et le cargo du précédent. Il reprend les surcharges de B31 :
  - la recette rustc de nixpkgs, avec LLVM 21.1.8 ;
  - le sha256 de Guix pour chaque source ;
  - aucun correctif de nixpkgs ;
  - le nettoyage de `vendor/` ;
  - cargo sans `cargo-auditable`, avec les correctifs CVE de B31 (5222, et 5223 sans tests).
- Versions : 1.92.0, 1.93.1, 1.94.1, 1.95.0, 1.96.1. Ce sont celles de Guix ; nixpkgs n'a de recette que pour 1.95.

**Avant lancement :**
- La fermeture des dérivations de `cargo-1.96.1` contient la chaîne entière : `mrustc-0.12.0-a822472b`, `rust-bootstrap-mrustc-1.90.0`, puis `rustc` et `cargo` de 1.91.1 à 1.96.1.
- Elle compte **0** graine Rust (`rust-*-x86_64-unknown-linux-gnu`, `rustc-bootstrap`, `cargo-bootstrap`).
- `rustc191` de B32 est la même dérivation que celle de B31 (`i4fvns13…`).

## Prédictions

| N° | Prédiction |
|---|---|
| C1 | Les 5 rustc (1.92.0 à 1.96.1) se construisent, chacun par le précédent, sans nouvelle surcharge. Prédiction risquée : des changements du bootstrap entre versions (stage0, options de `config.toml`) peuvent demander des retouches, qui seraient notées avec leur cause |
| C2 | Les 5 cargo se construisent avec les correctifs CVE de B31. Je ne prédis pas qu'ils s'appliquent tous à toutes les versions |
| C3 | Chaque nettoyage de `vendor/` retire plusieurs milliers de bibliothèques |
| C4 | La fermeture d'exécution de `rustc-1.96.1` ne contient aucune graine Rust, ni rien de mrustc |

**Aucune durée n'est prédite.** Pour repère, le seul maillon mesuré, rustc 1.91.1 en B31, a pris 43 min. Garde de disque à 8 G. Les maillons sont enchaînés par [b32-suite.sh](../b32-suite.sh), qui s'arrête au premier échec.
