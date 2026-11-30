# Jalon B37 : publication de l'image et de sa provenance signée (prédictions)

Écrites le 30/11/2026, avant le banc et avant la publication. C'est l'étape 3 de l'ordre accepté (« ok » aux suites de B33) : la chaîne au cache (B35, fait), le passage de référence avec provenance (B36, fait), **la publication de ses sorties et de la provenance signée**, puis la question du pod.

## Ce qui est publié

- **Sorties racines :** les 5 sorties de B36, dans le store `nix-b36`, qui est la source de la publication :

  | Attribut | Chemin |
  |---|---|
  | `liaisonRolldownFinale` | `1h4m84sm…-rolldown-binding-1.2.6` |
  | `liaisonLightningcssFinale` | `h8im10my…-lightningcss-node-1.33.0` |
  | `webuiFinale` | `732fphmn…-traefik-webui-3.7.16-finale` |
  | `traefikFinal` | `7w5i16fj…-traefik-complet-nix-3.7.16` |
  | `imageFinale` | `95qpcgni…-traefik.tar.gz` |

- **On publie leur fermeture de construction,** sources comprises, comme en B20 et B35.
- **La provenance est [b36-provenance.enonce.json](b36-provenance.enonce.json),** signée telle quelle par `supply-chain-attestation-1` (sha256 `6196fd4f9b88c1f4…`). La signature fige donc l'écart déjà écrit en B36 : `max-jobs = 2` et `cores = 6` ne figurent pas dans `nixBuildOptions`.

**Mesuré à sec, fin à 22:39:46Z,** en lecture seule sur `nix-b36` et `cache-openbao`, par les mêmes commandes que l'étape S2 de `b35-publier.sh` :
- 1 733 dérivations, 2 545 sorties ; 758 sorties sont valides dans `nix-b36`.
- **Les 1 787 sorties absentes de `nix-b36` sont toutes dans le cache.** Après publication, la fermeture de construction des 5 sorties sera donc complète dans `cache-openbao`.
- **135 chemins valides ne sont pas dans le cache,** pour 8,1 Gio de NAR non compressés. Les plus gros :
  - `clang-21.1.8-debug` (2,8 G), `compiler-rt-src` (1,1 G), `clang-21.1.8-lib` (0,8 G), `clang-src` (0,4 G) ;
  - les crates vendues des liaisons (0,3 G chacune), les modules Go de traefik (0,3 G) ;
  - les modules npm nettoyés de l'interface (0,3 G).

## Outils

- **[b35-publier.sh](../b35-publier.sh), inchangé,** avec :
  - `NOM=b37` ;
  - `RSRC=~/.cache/supply-chain-poc/nix-b36/racine` ;
  - `ATTRS_PUBLIES` égal aux 5 attributs ;
  - `PROV` égal au chemin absolu de l'énoncé, `PROV_SHA=6196fd4f9b88c1f4` et `SUJET_PROV=imageFinale`.
- **La branche « provenance » de ce script n'a encore jamais tourné :** S3, le jeton `nix-attestation`, S6, la vérification de S8 et le dépôt dans `attestations/` à S9.
- **[b35-banc.sh](../b35-banc.sh), inchangé, d'abord.** Il lance un OpenBao jetable avec une copie de `cache-openbao` par liens physiques, sur les **5 attributs en vraie grandeur**, et non sur sa petite fermeture par défaut. Les paramètres passent par l'environnement.
- **[b37-controles.sh](../b37-controles.sh), neuf, en lecture seule,** après le banc puis après la publication réelle. Il couvre ce que `b35-publier.sh` ne contrôle pas :
  - **C1 :** le vérificateur de S8 (`b16-attester.py verifier`) ne compare que le sha256 du fichier qu'on lui passe, ici l'image. Les 3 sujets-dossiers n'ont pas de sha256 et y sont ignorés. C1 compare chacun des 5 sujets de la provenance **signée** au narinfo publié. Pour les sujets-dossiers, il compare le `nixNarSha256` au NarHash du narinfo converti en hex. Pour les sujets-fichiers (`bin/traefik` et l'image), il compare le sha256 au fichier du store source, et l'annotation `nixNarHash` au NarHash du narinfo.
  - **C2 :** la longueur réelle des lignes d'audit `nix-transit/sign/attestation`. Les 408 806 octets de B36 ne sont qu'une estimation.
  - **C3 :** (réel seulement) Loki voit la signature de la provenance. S12 ne regarde que `sign/cache`.
  - **C4 :** un store vide, avec le cache seul comme substitut. `nix build --dry-run` des 5 attributs ne doit rien avoir à construire.
  - **C5 :** les chemins entrés dans `nix-b36` après la fin de B36. L'évaluation de S1 (`nix eval --store`) y copie très probablement la source du dépôt au commit courant. Cela ne touche ni la provenance ni la fermeture publiée, mais le store n'est plus strictement celui du passage.
- **Ordre :** commit des prédictions et des outils, puis banc, puis contrôles du banc. La publication réelle n'a lieu que si le banc donne 0 KO et que C1 et C2 sont conformes. Elle tourne en unité systemd, sous la garde de disque à 8 G. Les journaux du banc sont commités avant, car `b35-publier.sh` exige un arbre propre.

## Prédictions

| N° | Prédiction |
|---|---|
| L1 | **Banc :** 0 KO. 135 narinfo neufs, existants inchangés. S8 : signature DSSE vérifiée, témoin altéré refusé, sujet image « présent dans l'énoncé ». S10 : substitution des 5 racines réussie, NarHash égaux (5 OUI), témoin à l'ancienne clé refusé. Le cache réel reste à 3 461 narinfo et 2 attestations |
| L2 | **Contrôles du banc :** C1, 5 OK. C2 : une ligne de requête, entre 404 712 octets (l'énoncé en base64 seul) et 408 806 octets (l'estimation), et une ligne de réponse de moins de 10 000 octets. C4 : code 0, aucune dérivation à construire. C5 : un seul chemin nouveau, la source du dépôt (`…-source`) |
| L3 | **Réel :** 0 KO. 135 narinfo neufs, signés en lots par `supply-chain-nix-1`, compressés en zstd : le cache passe de 3 461 à 3 596 narinfo. La préparation fait entre 1,5 et 3,5 G (B35 : 27,1 G de NAR pour 7,4 G). Les nombres de NAR distincts et de chemins à adresse de contenu sont mesurés, pas prédits |
| L4 | Les narinfo existants sont inchangés. `nix store verify --all` du cache : code 0, 0 chemin non fiable, 3 596 chemins |
| L5 | S10 : substitution des 5 racines dans un store vierge, depuis le cache seul, réussie, NarHash égaux à `nix-b36`. Le témoin à la clé détruite `poc-nix-cache-1` est refusé |
| L6 | **Provenance publiée :** `attestations/95qpcgni6lbx3431792rwp93j2ps9c1h.provenance.dsse.json`, une signature `supply-chain-attestation-1`, énoncé de sha256 `6196fd4f9b88c1f4…`, inchangé. Copie dans `resultats/b37-provenance.dsse.json` |
| L7 | **Audit et Loki :** les 135 empreintes sont en clair dans l'audit et égales à la préparation. Loki voit `token-nix-b37-cache` (S12) et `token-nix-b37-attestation` (C3). C2 comme au banc |
| L8 | **Contrôles du réel :** C1, 5 OK ; C4, aucune dérivation à construire ; C5, un chemin nouveau de plus, la source du dépôt au commit du passage réel |
| L9 | La garde n'intervient pas. Durées mesurées, pas prédites |

## Limites connues avant le passage

- **Une seule provenance, celle de l'image,** rangée sous le chemin de l'image. Les 4 autres sorties en sont des sujets, mais n'ont pas de fichier d'attestation à leur nom.
- **Le sujet traefik est `bin/traefik`, pas le dossier.** Un vérificateur qui part du chemin de store de traefik doit savoir chercher le binaire.
- **Rien ne sort de la machine :** `cache-openbao` est un dossier local, et le cluster ne sert qu'à signer (périmètre « on s'en tient à nix »). B37 n'écrit pas dans Zot.
