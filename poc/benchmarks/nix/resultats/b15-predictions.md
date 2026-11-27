# Jalon B15 : sample-app construite depuis hex0 (prédictions)

Écrites le 27/11/2026, avant toute construction. Choix du propriétaire : « Construire sample-app ».

## Ce qui est construit, et où

- **Recette** : [b15/flake.nix](../b15/flake.nix), copie de `b5/flake.nix` avec le même nixpkgs (nixos-26.05, `0dc498bf`) et la même chaîne Go (gccgo, puis 1.20, 1.22, 1.24 et 1.26.10).
  - Une seule dérivation change : `web`. Ses dépendances npm passent par `importNpmLock` (une source par paquet, lue dans `package-lock.json`, en Nix pur), et non plus par `fetchNpmDeps`.
  - Raison : `fetchNpmDeps` et son crochet utilisent `prefetch-npm-deps`, un programme Rust. Ce programme fait entrer la graine binaire `rust-1.95.0-x86_64-unknown-linux-gnu.tar.gz`, avec `rustc-bootstrap` et `cargo-bootstrap`, que la trace `NONSOURCE` signale pour `b5#image`.
- **Cible** : `./b15#image`, qui comprend `./b15#app` (le binaire Go, avec `web/dist` intégré) et `./b15#web`.
- **Store** : un store neuf, `~/.cache/supply-chain-poc/nix-b15/racine`, sous les réglages suivants :
  - un seul substitut, notre cache `file://~/.cache/supply-chain-poc/nix-cache/cache-openbao` ;
  - une seule clé de confiance, `supply-chain-nix-1` ;
  - `require-sigs=true` ;
  - un `XDG_CACHE_HOME` vide ;
  - bac à sable obligatoire ;
  - constructions hors de `/tmp`.
- **Ce n'est pas un store vierge au sens de B7.** Le stdenv, Go et les sources déjà vues en B7 viennent de notre cache. Ce cache a été construit depuis hex0 en B7, puis re-signé en B13. Tout le reste est construit ici, sans autre substitut : Node, Python, la chaîne de l'image, etc.

## Mesures à sec, avant construction (27/11/2026)

- **Avec `b5`**, le store de B7 (qui contient déjà Go) devrait encore construire :
  - `web` : 753 dérivations, dont rustc, cargo et LLVM 21 ;
  - `app` : 755 dérivations ;
  - `image` : 988 dérivations.
- **Avec `b15`**, dans le même store :
  - `web` : 229 dérivations ;
  - `app` : 267 dérivations ;
  - `image` : 518 dérivations ;
  - `go` : 0 dérivation.
- **Trace `NONSOURCE`** :
  - pour `b5#image` : `rustc-bootstrap`, `rustc-bootstrap-wrapper-1.95.0` et `cargo-bootstrap` ;
  - pour `b15#image` : **vide**.
- **Fermeture des dérivations de `b15#image`** : 1 534 entrées. La recherche par nom (`rust`, `cargo`, `-x86_64-`, `.whl`, `.jar`, `.wasm`, `seed`) ne trouve que `hex0-seed` et les étages de bootstrap de nixpkgs.
- **Ce que demande l'image en plus** : environ 250 dérivations, dont fakeroot, shadow, util-linux, systemd-minimal-libs, glibc-locales, man-db, po4a, doxygen et une centaine de modules Perl. `buildLayeredImage` les tire par ses outils de construction, pas par le contenu de l'image (à vérifier en K5).

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| P1 | La construction de `b15#image` réussit dans le store neuf, sans aucun substitut autre que notre cache | code de `nix build`, journal |
| P2 | Chaque chemin substitué vient de `cache-openbao` et porte la signature `supply-chain-nix-1` ; tous les autres chemins valides sont construits ici (`ultimate`) | `nix path-info --json --all` comparé aux narinfo du cache |
| P3 | La seule graine binaire détectée reste `hex0-seed` : aucun nom `rust`, `cargo`, `bootstrap-tools`, `busybox`, `linux-amd64` ou `unknown-linux` dans le store, et la trace `NONSOURCE` est vide | recherche dans le store, trace |
| P4 | Le journal ne contient aucune tentative vers `tarballs.nixos.org` | grep du journal |
| P5 | Le binaire `sample-app` est statique : aucun en-tête `PT_INTERP` et aucune entrée `DT_NEEDED`. Avec `CGO_ENABLED=0`, aucune libc n'est liée : ni glibc, ni musl | `readelf -l`, `readelf -d`, `file` |
| P6 | La fermeture d'exécution de `app` n'est **pas** prédite : nixpkgs fait pointer la bibliothèque standard de Go vers `iana-etc`, `mailcap` ou `tzdata`, ce qui peut créer des références. Elle est relevée telle quelle | `nix path-info -r` |
| P7 | L'image ne contient que la fermeture de `app` (P6) et sa configuration : aucun shell, aucune libc, aucun gestionnaire de paquets | liste des couches, `config` |
| P8 | Écarts attendus face à une image « à la Chainguard », relevés et non corrigés : pas d'utilisateur (donc root), pas de `/etc/passwd`, pas de bundle CA, pas de `tzdata` hors fermeture | `config.User`, contenu des couches |
| P9 | `app` et `image` sont reproductibles : `nix build --rebuild` ne signale aucune différence | code de `--rebuild` |
| P10 | `web` est reproductible de la même façon | code de `--rebuild` |

## Limites connues avant la mesure

- **`marked.umd.js`** est un fichier préconstruit par l'amont. Il vient de l'archive npm de `marked` 16.4.1, vérifiée par empreinte, et il est copié tel quel dans `web/dist`, puis dans le binaire. Il n'est pas reconstruit depuis ses sources TypeScript.
- **Sources de Node 24.22.3** : l'archive peut contenir des blobs pré-générés (WebAssembly de `undici`, de `cjs-module-lexer` ou d'`amaro`, par exemple). Ils sont comptés en K9 et ne sont pas audités.
- **Pas de provenance** : ce jalon construit et vérifie, il ne signe rien et n'émet aucune attestation. Ce n'est donc pas du SLSA L3. Signer les nouveaux chemins avec `supply-chain-nix-1` demanderait un nouveau jeton fils, donc un accord.
- **Recherche par nom** : comme en B7, c'est une borne. Un binaire mal nommé et non marqué y échapperait.

## Additif du 27/11/2026, avant le passage 2 (choix « Épingler aa78545f »)

- **Changement :** `b15/flake.nix` épingle la source de fakeroot sur le commit `aa78545fdb4bcc61e485ed81954a7c062f39157b` de salsa, avec le NAR mesuré `sha256-tZn0YTTeY+sh1mRYZUDDwwD/t01Ssr+QMSandJ/LOGc=`. Les dérivations de `app` et `web` ne changent pas (`497z5gsd…` et `03akrcvz…`).
- **Ce qui reste à construire :** dans le store de B15, 7 dérivations (fakeroot et les six de l'image).
- **La source n'est pas retéléchargée :** au passage 1, Nix a enregistré l'arbre reçu de salsa au chemin de son empreinte réelle (`vd9sx296…-source`, `ultimate`). Il l'a fait malgré l'échec, et ce chemin sert tel quel.
- **Corrections du script, faites avant de lancer :**
  - K1 compte sans les `.drv` ;
  - K2 ne retient que des noms entiers ;
  - `REPRISE=1` ne saute plus que le refus du store existant, et L1 ne construit que ce qui manque.

| N° | Prédiction |
|---|---|
| P11 | fakeroot et l'image se construisent dans le store de B15, sans aucun autre téléchargement ni substitut |
| P7, P8 et P9 pour l'image | Mêmes prédictions qu'au tableau ci-dessus |
