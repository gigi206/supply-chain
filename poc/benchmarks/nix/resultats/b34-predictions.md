# Jalon B34 : crates des liaisons nettoyées de leur code précompilé (prédictions)

Écrites le 28/11/2026, avant la construction. Accord du propriétaire : « ok », en réponse à la liste des suites de B33, dont « le nettoyage de ces crates ». C'est la limite écrite dans [b33.md](b33.md) : sous la règle de B29 (« Oui tout wasm »), les crates des liaisons devraient être nettoyées comme le `vendor/` de rustc.

## Recette

[b34/flake.nix](../b34/flake.nix) : celle de B33, plus `nettoyerCratesVendues`. C'est une copie du dossier produit par `fetchCargoVendor`, nettoyée par [b34-nettoyer-crates.py](../b34-nettoyer-crates.py), qui remplace le `cargoDeps` des deux liaisons finales. Le reste ne change pas.

**Critère du nettoyage :** l'union de deux tests.
- **Extension :** `.a .dll .exe .lib .o .obj .so .dylib .wasm .node .pdb`. C'est le motif de B31, élargi aux objets et au wasm, que le motif de B31 aurait laissés passer (`.o` wasm de wit-bindgen, `wasi-cli@0.2.0.wasm`).
- **Signature :** archive `ar`, PE (`MZ`), wasm (`\0asm`), ELF, Mach-O.
- **Fichiers vidés plutôt que retirés :** ceux qu'un `include_bytes!` ou `include_str!` de leur crate inclut. Ce sont les trois `node-*.lib` de `napi-build` 1.2.1 (lightningcss), dans un module `windows` compilé sans condition.
- Les `.cargo-checksum.json` ont `"files": {}` : il n'y a aucune somme à retoucher.
- **Le nom de la copie reste celui de l'original** (`…-vendor`) : le dossier de construction `/build/<nom>-vendor/` est inscrit dans les `.node` (chemins des messages de panique, lus dans les `.node` de B33).

**Mesuré avant lancement :**
- **Essai du nettoyeur sur des copies des deux `vendor` de B33**, hors store :
  - rolldown : 25 fichiers retirés, dans 11 crates ;
  - lightningcss : 2 815 retirés et 3 vidés, soit 2 818 ;
  - c'est exactement le relevé de B33. Ensuite, un balayage par `file` ne trouve plus **aucun** binaire (ELF, PE, `ar`, wasm, Mach-O, COFF).
- **L'écart entre 2 818 (extension) et 2 795 (signature) chez lightningcss :** 23 fichiers `.a` de `winapi-*-gnu` sont des scripts d'éditeur de liens en texte (`INPUT(…)`). Ils sont retirés avec le reste de leur crate.
- **Inclusions :**
  - seul `napi-build` inclut un fichier retiré, par `include_bytes!` ;
  - `wit-bindgen` et `wit-bindgen-rt` ne lisent leurs objets que pour une cible wasm : leur `build.rs` s'arrête avant si `target_family != "wasm"` ;
  - `wasi-cli@0.2.0.wasm` n'est cité que dans `src/examples`, compilé seulement sous `cfg(docsrs)`.
- **Dérivations à construire :** 12, à savoir les 2 `vendor` nettoyés, les 2 liaisons, l'interface, traefik et 6 pour l'image. La fermeture des dérivations de `imageFinale` compte 2 059 chemins, contre 2 056 en B33 (les 2 copies et le script).

## Prédictions

| N° | Prédiction |
|---|---|
| G1 | Les 2 dérivations de nettoyage retirent 25 fichiers (rolldown), et 2 815 plus 3 vidés (lightningcss), comme l'essai. Un balayage par signature de leurs sorties ne trouve aucun binaire |
| G2 | Les 2 liaisons se construisent : aucune crate compilée pour Linux ne lit un fichier retiré, et `napi-build` compile avec ses `.lib` vides |
| G3 | **Les 2 `.node` ont le même sha256 qu'en B33** : `11c16736…` (rolldown) et `b546d265…` (lightningcss). C'est la preuve que les octets retirés n'entraient dans aucune sortie |
| G4 | `webuiFinale` : `diff -r` vide avec celle de B33, et donc avec l'archive de release |
| G5 | `bin/traefik` a le même sha256 qu'en B33. Les chemins de store de traefik et de l'image changent : ce sont des dérivations adressées par leurs entrées. Je ne prédis donc **pas** l'image identique à celle de B33 |
| G6 | Sous podman sans root, par [b34-temoin.sh](../b34-temoin.sh) (celui de B33) : `/dashboard/` répond 200 sans `api.dashboard=false`, avec 0 ERR, UID 65532 et aucune capacité. Les JS servis sont identiques à `webuiFinale` |
| G7 | `--rebuild` donne des sorties identiques pour les 7 attributs : les 2 `vendor` nettoyés, les 2 liaisons, l'interface, traefik et l'image |
| G8 | La fermeture des dérivations de l'image ne contient aucune graine Rust et un seul `hex0-seed`, comme en B33 |

## Limites connues d'avance

- **Les tables de données générées restent**, car ce ne sont pas du code : DFA de `bstr` et `regex-automata`, `.fst` d'`unicode-ident`, données `browserslist` d'`oxc-browserslist` et de `browserslist-data`, fichiers de test. Certaines sont incluses dans les liaisons (par exemple les DFA de `bstr`). Les reproduire à partir de leurs générateurs serait un autre jalon.
- **La source nettoyée de rustc (motif de B31) n'est pas concernée par B34.** Un balayage par signature de la source 1.95.0 nettoyée trouve encore de nombreux binaires sous `src/llvm-project` (Mach-O, ELF, PE, `ar`, wasm, d'après les noms : des entrées de test de LLVM). Le décompte hors `llvm-project` est en cours. C'est un point à trancher avec le propriétaire avant toute mise de la chaîne Rust dans le cache signé.
- **Ce que B34 ne fait pas :** ni publication, ni signature, ni pod.
