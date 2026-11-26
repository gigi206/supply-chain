# Jalon B5 à sec : Go amorcé depuis les sources (gccgo), prédictions avant passage

Suite n° 2 du [relevé B3](b3-voie-x86_64.md), enchaînée après [B4](b4.md) sur la demande du propriétaire (« On avance ? »).

## Conception (décidée avant passage)

**Base** : même révision de nixpkgs que B4 (`0dc498bfe49b`, nixos-26.05), en `git+https` avec `shallow=1`. Le `ref=nixos-26.05` est explicite, pour que le verrou dise vrai (constat C4 de B4).

**Surcouche** : `go_1_26` est remplacé par `go_1_26.overrideAttrs`. Lu dans `1.26.nix` à cette révision, `goBootstrap` est une liaison `let` utilisée seulement par `env.GOROOT_BOOTSTRAP`, `disallowedReferences` et `passthru`.

**Chaîne**, choisie par la règle de Go (Go 1.N demande Go 1.M, M = N-2 arrondi au pair inférieur) :

| Étape | Rôle |
|---|---|
| gccgo de gcc 15.3.0 | `libgo/VERSION` : go1.18, lu sur gcc-mirror au tag `releases/gcc-15.3.0` |
| Go 1.20.14 | demande Go ≥ 1.17 : gccgo (go1.18) convient en théorie |
| Go 1.22.12 | demande Go 1.20 |
| Go 1.24.13 | demande Go 1.22 |
| Go 1.26.10 | recette de nixpkgs |

**Deux autres chaînes, non retenues, citées pour mémoire :**
- avant [NixOS/nixpkgs#322825](https://github.com/NixOS/nixpkgs/pull/322825), nixpkgs construisait Go 1.22 **directement** par `gccgo12` sur musl, avec `GOROOT_BOOTSTRAP` sur le paquet gccgo lui-même ;
- [NixOS/nixpkgs#435345](https://github.com/NixOS/nixpkgs/pull/435345) passe par Go 1.17.

**Recettes intermédiaires** : minimales (`make.bash`, `CGO_ENABLED=0`, sans correctif ni test), copiées de la forme de nixpkgs. Pour gccgo, `GOROOT_BOOTSTRAP` pointe sur le paquet gccgo, comme le faisait nixpkgs ; pour les Go suivants, sur `share/go`.

**Empreintes des sources** : lues dans `https://go.dev/dl/?mode=json&include=all`, une liste de 371 versions.

| Archive | sha256 |
|---|---|
| go1.20.14.src.tar.gz | `1aef321a…` |
| go1.22.12.src.tar.gz | `012a7e1f…` |
| go1.24.13.src.tar.gz | `639a6204…` |

Ces empreintes sont lues, **non contrôlées par téléchargement**. Seul recoupement : l'empreinte de go1.26.10 dans cette liste (`fd63e883…`) est identique à celle de nixpkgs.

## Mesures et prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| H1 | Graines de `.#app` par la méthode de B4 (nom, builder, exécutables) | **`go1.24.13.linux-amd64.tar.gz` absent** ; restent `hex0-seed` et le Rust 1.95.0 de `prefetch-npm-deps` |
| H2 | Trace `NONSOURCE` de `allowNonSourcePredicate` | Plus de `go-…-bootstrap` ; restent `rustc-bootstrap`, `rustc-bootstrap-wrapper` et `cargo-bootstrap` |
| H3 | Graines de la fermeture de `gccgo` seule | Aucune nouvelle : `hex0-seed` seulement, avec les sources (gcc 15.3.0 et ses dépendances) |
| H4 | Dérivations ajoutées à `.#app` par rapport à B4 (1 799) | Entre + 5 et + 60 : gcc avec le frontal Go, et ses éventuelles dépendances propres, plus 3 Go intermédiaires |
| H5 | L'évaluation réussit, sans erreur ni avertissement de la surcouche | Réussite |

## Limite, écrite avant le passage

L'évaluation prouve **la forme du graphe**, pas que la chaîne compile. Il n'est pas établi que gccgo (go1.18) construise Go 1.20, ni que Go 1.20 construise 1.22, etc. Seule une construction réelle le dira.
