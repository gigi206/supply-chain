# Jalon B36 : passage de référence de l'image, avec provenance (prédictions)

Écrites le 30/11/2026, avant le passage. C'est l'étape 2 de l'ordre retenu en B35, sur l'accord « ok » donné à la liste des suites de B33 : la chaîne au cache (B35, fait), **puis un passage de référence qui substitue la chaîne depuis le cache et écrit la provenance de l'image**, puis la publication, puis la question du pod.

## Ce qui est fait

- **Outil :** [b17.sh](../b17.sh), inchangé, avec `DOSSIER=b34`, `NOM=b36` et `CIBLES_B17="liaisonRolldownFinale liaisonLightningcssFinale webuiFinale traefikFinal imageFinale"`.
- **Lancement :** unité `nix-b36` (`systemd-run --user --collect --same-dir -E PATH -E HOME`), sous la garde de disque [b26-garde-disque.sh](../b26-garde-disque.sh) à 8 G.
- **Store neuf** `~/.cache/supply-chain-poc/nix-b36`. Son seul substitut est une vue de `cache-openbao` (3 461 narinfo), qui exige la signature `supply-chain-nix-1`.
- **Provenance** SLSA v1, écrite par le passage qui construit, non signée ici. Sa signature viendra avec la publication (étape 3).
- Le store `nix-b36` sera la source de cette publication, comme `nix-b19` l'a été pour B20.

## Mesuré à sec (19:58:45Z à 19:58:59Z)

Dans un store d'essai neuf, effacé ensuite, avec les options de `b17.sh` : [b36-a-sec.txt](b36-a-sec.txt), au commit `63d05a6e`.

- **Les 5 sorties ont les chemins de `nix-b25`,** et aucune n'est dans le cache :

  | Attribut | Chemin |
  |---|---|
  | `liaisonRolldownFinale` | `1h4m84sm…-rolldown-binding-1.2.6` |
  | `liaisonLightningcssFinale` | `h8im10my…-lightningcss-node-1.33.0` |
  | `webuiFinale` | `732fphmn…-traefik-webui-3.7.16-finale` |
  | `traefikFinal` | `7w5i16fj…-traefik-complet-nix-3.7.16` |
  | `imageFinale` | `95qpcgni…-traefik.tar.gz` |

- **91 dérivations à construire et 312 chemins à télécharger** (1,9 G, 7,5 G une fois dépaquetés).
- **Parmi les 91 dérivations,** aucun rustc, aucun cargo et aucun LLVM complet. On y trouve :
  - clang, lld et les binutils de LLVM 21.1.8 ;
  - pour wasm32-wasi : compiler-rt, wasilibc et libcxx, puis es-module-lexer et llhttp ;
  - `nodejs-slim-sans-wasm-amont-24.22.3` (B30), avec ses tests ;
  - le Python de `fetchCargoVendor` et ses paquets ;
  - les deux liaisons, avec leurs crates vendues et nettoyées (B34) ;
  - l'interface, traefik, ses modules Go et l'image ;
  - des sources à sortie fixe, téléchargées chez l'amont : crates, archives npm, modules Go, sources de LLVM et de traefik.
- **Les 22 chemins rustc et cargo sont substitués,** pas construits. Il y a les rustc, les enveloppes et les cargo de 1.91.1 à 1.96.1, et 4 crochets de construction. La fermeture d'exécution de `cargo-1.96.1` porte en effet les rustc et cargo 1.91.1 à 1.95.0 : je l'ai lu dans `nix-b25`, sans en chercher la cause.

## Prédictions

| N° | Prédiction |
|---|---|
| J1 | **E1 et E2 :** les 5 sorties évaluées depuis le commit sont celles du tableau ci-dessus. Les 5 sont « absent du cache », la vue garde 3 461 narinfo |
| J2 | **E3 :** la ligne à sec du passage donne 91 dérivations à construire et 312 chemins à télécharger. La construction réussit, sans aucune ligne vers `tarballs.nixos.org` |
| J3 | **Aucun rustc ni cargo n'est construit :** aucune dérivation `rustc-*`, `cargo-*` ou `rust-bootstrap-*` n'est dans la liste du passage |
| J4 | **Reproductibilité entre stores :** les NarHash des 5 sorties dans `nix-b36` sont égaux à ceux de `nix-b25`. Rolldown `sha256-vkZvqFmY…`, lightningcss `sha256-8CtVxElE…`, interface `sha256-xugFkNvv…`, traefik `sha256-qC4dsF3j…`, image `sha256-QA4NtRMQ…`. E4 les annonce « absent du cache (chemin nouveau) » ; la comparaison avec `nix-b25` est faite après le passage, en lecture seule |
| J5 | **E5 et E6, provenance :** aucune ligne KO ; tous les sujets ont un sha256 égal au fichier ; `buildType`, `externalParameters` et `builder.id` sont présents ; le nombre de FOD de la fermeture est égal au nombre de sources listées. Les heures et l'invocation sont celles de l'unité |
| J6 | **Garde :** elle n'intervient pas. Il y a 112 G libres au départ, et le store neuf devrait rester sous 40 G |
| J7 | **Durée :** non prédite, elle est mesurée. clang 21 et les tests de Node en font l'essentiel |

## Après le passage, hors de B36

Publication des sorties et de la provenance signée par [b35-publier.sh](../b35-publier.sh) (`RSRC` = `nix-b36`, `PROV`, `PROV_SHA`, `SUJET_PROV=imageFinale`), puis la question du pod.

## Additif du 30/11/2026 (après le passage 1, avant le passage 2)

- **Passage 1, de 20:00:03Z à 20:08:38Z :** systemd-oomd a tué l'unité `nix-b36` ([relevé systemd](b36-journaux/b36-passage1-systemd.txt), [journal](b36-journaux/b36-passage1.log)). La pression mémoire de la session utilisateur était de 64,16 %, pour un seuil de 50 % pendant plus de 20 s. L'unité occupait 21,2 G, pour un pic de 21,3 G.
- **Cause :** l'hôte a 61 G de RAM, sans swap, et les trois VM du cluster en occupent environ 27 G. Avec `max-jobs = auto` et `cores = 0`, Nix construisait en même temps clang, lld et le mypy du Python de `fetchCargoVendor`, chacun sur 16 cœurs. clang en était à 465 fichiers sur 2 258.
- **Effet sur le passage :** E1, E2 et la ligne à sec d'E3 étaient conformes (J1 et la première moitié de J2). Il n'y a eu ni construction complète ni provenance.
- **Store effacé :** le store `nix-b36` (12 G) a été effacé, pour que `b17.sh` reparte d'un store neuf. Le journal complet de la construction est gardé hors du dépôt, compressé.
- **Passage 2 :** même commande, avec en plus `NIX_CONFIG` à `max-jobs = 2` et `cores = 6`, passé à l'unité par `-E`. Ces deux réglages ne changent ni les dérivations ni les chemins. Ils n'apparaissent pas dans les `options` de la provenance, que `b17.sh` tire de sa propre liste : c'est un écart à noter dans les résultats.
- **Prédictions inchangées,** J4 compris : si `cores` changeait une sortie, J4 le montrerait. J7 (durée) sera plus longue.
