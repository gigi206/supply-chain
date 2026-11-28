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

## Additif du 28/11/2026 : diagnostic du passage 1, et passage 2 (avant de le lancer)

**Passage 1 (14:53Z à 14:55:47Z) :** rustc 1.92.0 échoue en 26 s : `the lock file …/Cargo.lock needs to be updated but --frozen was passed`. **C1 est fausse.**

**Diagnostic** (rustc192Diag, bootstrap verbeux, arbre gardé, puis empreintes par phase) :
- **La commande :** l'échec vient de `cargo build … --frozen --features "llvm max_level_info" --manifest-path compiler/rustc/Cargo.toml`, lancé par le bootstrap avec notre cargo 1.91.1. Il se reproduit hors de Nix dans l'arbre gardé, par `nix shell --store`.
- **Le verrou de l'arbre :** il est **exactement** le `Cargo.lock` de 1.91.1 (sha256 `b89b588a…`), et non celui de l'archive 1.92.0 (`e832b4a5…`). Les empreintes par phase montrent `e832…` après le dépaquetage, avant `configure` et avant la construction : il est donc remplacé **pendant** le bootstrap.
- **Cause, lue dans `src/bootstrap/src/core/build_steps/compile.rs` de 1.92 :** pour stage0, le bootstrap recopie la bibliothèque du compilateur d'amorçage (`cp_link_r(initial_sysroot/lib, stage0-sysroot/lib)`). Celle de notre rustc 1.91.1 contient `lib/rustlib/rustc-src/rust`, une copie de ses sources (le composant `rustc-dev`, que la recette de nixpkgs installe par défaut avec `enableRustcDev = true`). Le même chemin du sysroot est un lien vers la racine de la source en cours de construction (même fichier, plus bas). La copie écrase donc la source 1.92 par celle de 1.91.
- **Pourquoi 1.91 était passé :** l'amorce mrustc n'avait pas `rustc-src`. Un rustc publié n'en a pas non plus.
- Le nettoyage de `vendor/` n'est pas en cause : cargo 1.91 accepte en `--frozen` la source 1.92, nettoyée ou non, hors du bootstrap.

**Corrections, qui forcent la reconstruction de 1.91 :**
1. **Maillons sans `rustc-dev`** (`enableRustcDev = false`).
2. **Source nettoyée par version, en dérivation à part** (`sourceRustcNettoyee`), donnée à rustc et à cargo, sur le modèle de B26. Au passage 1, le cargo 1.91 recevait l'archive brute avec ses bibliothèques précompilées, ce qui allait contre la règle de B29. Désormais, chaque archive brute n'a qu'un dépendant, sa dérivation de nettoyage.

| N° | Prédiction |
|---|---|
| C0 | rustc et cargo 1.91.1 se reconstruisent avec ces deux corrections |
| C1b | rustc 1.92.0 passe l'étape où il échouait, et les 5 maillons se construisent |

## Additif du 28/11/2026, 16:10Z : passage 3 (avant de le lancer)

- **Passage 2 :** rustc et cargo 1.91.1 se reconstruisent, à 15:46:28Z et 15:50:01Z (**C0 juste**). rustc 1.92.0 passe l'étape du verrou et construit son compilateur de stage1 : la correction de `rustc-dev` tient.
- **Il échoue ensuite, à 16:08:29Z, à la documentation de `core` pour `wasm32-unknown-unknown` :** `error: missing documentation for a module` sur `library/core/src/os/mod.rs:13` (`pub mod darwin {}`), avec la note « `-D missing-docs` implied by `-D warnings` ». **C1b est fausse.**
- **Correction :** à partir de 1.92 seulement, `--set=rust.deny-warnings=false`, pour que les avertissements ne bloquent plus. 1.91.1 reste la même dérivation (`zd05xz86…`).

| N° | Prédiction |
|---|---|
| C1c | rustc 1.92.0 passe la documentation, puis les maillons jusqu'à 1.96 se construisent |

**Aucune durée n'est prédite.** Pour repère, le seul maillon mesuré, rustc 1.91.1 en B31, a pris 43 min. Garde de disque à 8 G. Les maillons sont enchaînés par [b32-suite.sh](../b32-suite.sh), qui s'arrête au premier échec.

## Additif du 28/11/2026, 18:44Z : passage 4 (avant de le lancer)

- **Passage 3 :** rustc 1.92.0 passe la documentation et se construit (16:47:24Z). Suivent cargo 1.92.0, puis rustc et cargo 1.93.1 et 1.94.1, ces derniers à 18:15:12Z. rustc 1.95.0 compile jusqu'à sa phase finale (`fixupPhase`).
- **À 18:39:53Z, la garde arrête la suite :** il reste 7 G libres, sous le plancher de 8 G. Ce n'est pas un échec de la recette. C1c n'est donc ni juste ni fausse à ce stade.
- **Place faite :** je retire du store de banc les quatre sources nettoyées de 1.91.1 à 1.94.1, soit 13,1 G (`nix store delete`, chemins nommés). Leurs maillons sont déjà construits, et les archives d'origine restent, ce qui permet de les refaire. Je n'ai pas lancé de ramasse-miettes : faute de racines (`--no-link`), il effacerait tout le store. Il reste 37 G libres.
- **Relance de la même suite, au même commit de flake, à 18:44:53Z.** Les maillons 1.92 à 1.94 sont déjà valides ; rustc 1.95.0 repart de zéro. **C1c reste la prédiction en jeu**, sans nouvelle surcharge.

## Additif du 28/11/2026 : passage 5 (écrit avant de le lancer ; relance à 19:46:37Z)

- **Passage 4 :** rustc 1.95.0 (19:09:48Z), cargo 1.95.0 (19:13:58Z) et rustc 1.96.1 (19:43:01Z) se construisent. **C1c est juste** : les 5 rustc, de 1.92.0 à 1.96.1, sont construits, chacun par le précédent.
- **cargo 1.96.1 échoue à 19:43:22Z, à l'application des correctifs :** `Reversed (or previously applied) patch detected!` sur CVE-2026-5222. **C2 est fausse** pour 1.96.
- **Vérification sur les fichiers de cargo extraits de la source 1.96.1 :** les deux correctifs, 5222 et 5223 sans tests, s'appliquent **à l'envers** à blanc (`patch -R --dry-run`, code 0). À l'endroit, chacun a un morceau qui échoue. La source 1.96.1 contient donc déjà les deux corrections.
- **Correction :** les correctifs ne s'appliquent qu'en dessous de 1.96 (`lib.versionOlder version "1.96"`), dans b32 et dans la copie de b33. Dérivations, mesurées avant et après : cargo 1.95.0 reste `rmy8c9fp…`, cargo 1.92.0 est `ylqg55g2…`, cargo 1.96.1 passe de `zfrlylh7…` à `7mgvcqa4…`, sans correctif. Toute la fermeture de B33 en dépend : son image devient `swwf3ddp…`.

| N° | Prédiction |
|---|---|
| C2b | cargo 1.96.1 se construit sans correctif ; B33 démarre ensuite |
