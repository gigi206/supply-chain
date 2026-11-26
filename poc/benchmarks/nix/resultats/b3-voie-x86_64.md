# Relevé B3 : voie x86_64 depuis les sources, pour le stdenv et pour Go (26/11/2026)

Suite n° 1 du [jalon B2](b2.md), choisie par le propriétaire (« Lire la voie x86_64 »). C'est une **lecture seule** : rien n'a été évalué ni construit.

Sources lues :
- le nixpkgs épinglé du banc B (`nixos-25.11`, `b6018f87da91`, dernière activité de la branche le 30/06/2026) ;
- les branches `nixos-26.05` (tête `0dc498bfe49b`, 22/11/2026) et `master` (tête `7040a0e24f78`, relevée à 17:03:42Z), lues par l'API GitHub ;
- la page [go.dev/doc/install/source](https://go.dev/doc/install/source).

Précision du propriétaire pendant le relevé : **glibc de préférence, pas musl**.

## 1. Le stdenv x86_64 part de `hex0` depuis nixpkgs 26.05

**Ce qui a changé :**
- Dans le nixpkgs épinglé (25.11), la chaîne depuis les sources s'arrêtait à i686 (constat C2 de B2).
- La PR [NixOS/nixpkgs#479322](https://github.com/NixOS/nixpkgs/pull/479322), « minimal-bootstrap: Hook up with stdenv », a été fusionnée dans `staging` le 28/01/2026 (commit `5500570e9fb6` du 26/01/2026). Elle ajoute `pkgs/stdenv/linux/stage0.nix`.
- `tinycc-musl` y déclare désormais `i686-linux` **et `x86_64-linux`**, sur `nixos-26.05` comme sur `master`.
- La liste des plateformes de stage0-posix ajoute `riscv64-linux` sur `master`.

**Fonctionnement de `stage0.nix`** (même texte sur `nixos-26.05` et `master` pour ce qui suit) :
- `minbootSupportedSystems = [ "i686-linux" "x86_64-linux" ]`. Sur ces deux plateformes, le stdenv part de `minimal-bootstrap` **sans option à poser**. L'archive `bootstrap-tools` ne sert plus qu'aux autres plateformes.
- Pour une libc **glibc**, le compilateur de départ est `minimal-bootstrap.gcc-glibc` et la libc `minimal-bootstrap.glibc`. Pour une libc musl, ce sont `gcc-latest` et `musl-static`.
- `disallowedInFinalStdenv` contient toutes les sorties de `minimal-bootstrap`. Le stdenv final les reçoit en `disallowedRequisites` (`stdenv/linux/default.nix`, ligne 734 sur `nixos-26.05`, ligne 726 sur `master`). Aucun paquet construit par le stdenv final ne peut donc référencer un outil du bootstrap.
- Écart relevé par `diff` entre les deux branches : `master` ajoute `checkVersion`/`checkBootstrapPackages` et `__structuredAttrs` ; la sélection du compilateur et de la libc est identique.
- `checkBootstrapPackages` avertit si un paquet du bootstrap est plus récent que son homologue de nixpkgs. Ce contrôle a été ajouté sur `master` le 19/08/2026 (`44e81d7b1794`) ; il n'est pas dans 26.05, dont le dernier changement de `stage0.nix` reste `5500570e9fb6`.

**glibc ou musl** (demande du propriétaire), d'après `minimal-bootstrap/default.nix` sur `master`. Sur `nixos-26.05`, le schéma est le même, avec d'autres fichiers : `gcc-latest` (`gcc/latest.nix`) est construit par `gcc10` avec `gnumake-musl`, puis `glibc` et `gcc-glibc` (`gcc/glibc.nix`) par `gcc-latest`.
- La chaîne intermédiaire passe **par musl** : `tinycc-musl`, puis `gcc46`, `gcc10`, `gcc-latest` (lié à musl), et des outils statiques.
- Ces outils construisent `glibc` (avec `gcc-latest-unwrapped`), puis `gcc-glibc`, qui est lié à cette glibc.
- Le stdenv x86_64 standard démarre donc sur un gcc et une glibc, et musl n'y sert que d'outil de construction transitoire.
- J'en déduis, sans l'avoir évalué, que les sorties finales sont liées à la glibc de nixpkgs et ne contiennent pas musl. L'interdit `disallowedRequisites` le garantit à la construction.
- Un binaire Go `CGO_ENABLED=0`, comme celui du banc, n'est lié à aucune libc.

## 2. Go part toujours d'un binaire go.dev

**Sur `nixos-26.05` et `master`**, Go 1.26 et 1.27 utilisent `bootstrap124.nix`, c'est-à-dire le binaire `https://go.dev/dl/go1.24.13.linux-amd64.tar.gz`. Ce binaire est marqué `sourceProvenance = binaryNativeCode`.

**Ce que dit la doc de Go** ([go.dev/doc/install/source](https://go.dev/doc/install/source)) :
- La règle : Go 1.N demande un Go 1.M, où M vaut N-2 arrondi au pair inférieur. Appliquée par moi, cela donne 1.24 pour Go 1.26 et 1.27 ; la page ne cite pas ces deux versions.
- Go 1.4 est le dernier compilateur écrit en C (branche `release-branch.go1.4`).
- gccgo peut servir d'amorce ; la page ne cite que gccgo 5.

**Les travaux nixpkgs en cours :**
- **[NixOS/nixpkgs#435345](https://github.com/NixOS/nixpkgs/pull/435345)**, « go_1_{24,25}: Fully bootstrap from source on supported platforms ». Elle propose la chaîne **gccgo → Go 1.17 → 1.20 → 1.22 → 1.25**, et garde le binaire sur les plateformes non couvertes. Son état au relevé : **brouillon, en conflit, base `staging`**, dernière mise à jour le 05/09/2026. Une revue de changement a été écartée le 22/08/2025 (motif : elle cassait FreeBSD).
- **L'issue [NixOS/nixpkgs#277244](https://github.com/NixOS/nixpkgs/issues/277244)**, « Bootstrap go from source », est ouverte depuis le 28/12/2023. Un commentateur y cite le 06/06/2025 Go parmi les dépendances non construites depuis les sources qu'il rencontre le plus avec `allowNonSource = false` ; il précise que c'est une donnée « unscientific ».
- **L'historique :** nixpkgs a déjà utilisé gccgo pour amorcer Go (musl, RISC-V : [NixOS/nixpkgs#207681](https://github.com/NixOS/nixpkgs/pull/207681), [NixOS/nixpkgs#211717](https://github.com/NixOS/nixpkgs/pull/211717)). Cette amorce a été retirée par [NixOS/nixpkgs#322825](https://github.com/NixOS/nixpkgs/pull/322825), fusionnée le 29/06/2024.
- **Fait de gouvernance, à lire sans interprétation :** le relecteur de #435345 cite [NixOS/nixpkgs#484927](https://github.com/NixOS/nixpkgs/pull/484927) le 29/01/2026. Ce n'est pas une voie alternative : c'est « ci/OWNERS: remove golang maintainer », fusionnée le même jour.
- **gccgo** est dans le nixpkgs épinglé (`gccgo`, `gccgo13` à `gccgo15`) : c'est la porte d'entrée de la chaîne de #435345. Le gccgo d'une chaîne depuis les sources devrait lui-même être construit par le stdenv amorcé depuis `hex0`. Ce n'est pas vérifié.

## 3. Ce que le relevé permet de dire

- **Avec nixpkgs 26.05 (stable)**, la chaîne C de x86_64 part de `hex0`, en glibc, sans réglage. La graine `bootstrap-tools` et `busybox` de B2 disparaissent (lu, non évalué).
- **Go reste une graine binaire dans nixpkgs**, sur toutes les branches lues. La voie depuis les sources est connue et documentée par Go (gccgo, ou Go 1.4 en C). En amont, elle est proposée mais non fusionnée, et la PR est en brouillon depuis plus d'un an.
- **Rust** (graine de B2, par `prefetch-npm-deps`) n'a pas été relu ici.
- `sourceProvenance` et `allowNonSource = false` donnent un moyen **outillé** de lister les graines binaires, plus sûr que la recherche par nom de B2. Je n'ai pas vérifié que `hex0-seed` et `bootstrap-tools` portent cette marque.

## Suites possibles (à décider par le propriétaire)

1. **Évaluation à sec sur `nixos-26.05`** (sans construction). Il faudrait un flake séparé, épinglé par révision, à côté du banc B. Elle compterait les graines de `.#app` et de `.#image` avec la méthode de B2, puis avec `allowNonSource = false`, pour confirmer la disparition de `bootstrap-tools`.
2. **Go depuis les sources, en surcouche de nixpkgs** (`goBootstrap` passé par `overrideAttrs`) : gccgo → 1.17 → 1.20 → 1.22 → 1.24 → 1.26, sur le modèle de #435345. Une première évaluation à sec suffit pour voir la fermeture. La construction réelle est une autre étape.
3. **Rust** : relire si nixpkgs sait amorcer Rust sans binaire, ou retirer Rust de la fermeture (suite n° 2 de B2).
