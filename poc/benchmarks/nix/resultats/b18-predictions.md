# Jalon B18 : sample-app en Go 1.26.11 (prédictions)

Écrites le 27/11/2026, avant la construction. Choix du propriétaire : « Oui », en réponse à « On passe la chaîne Nix en Go 1.26.11 par une surcouche ? ».

## Pourquoi

- **La faille :** `GO-2026-6859` (alias CVE-2026-97054), « HTTP/1 server crash due to MaxBytesReader header race in net/http ».
  - Elle touche la bibliothèque standard de 0 jusqu'à 1.26.11 (exclu), et de 1.27.0 jusqu'à 1.27.4 (exclu).
  - Elle a été publiée le 2026-11-11T02:51:11Z, d'après https://vuln.go.dev/ID/GO-2026-6859.json, lu le 27/11.
- **Les produits actuels :** le binaire de B15 et B17 déclare `go1.26.10` (`go version -m`), donc il est dans l'intervalle affecté.
- **Le scanner ne peut pas trancher :** Grype 0.104.1 (`mise.toml`), lancé hors réseau sur ce binaire avec la seule base de l'hôte (construite le 2026-11-04T06:20:59Z), ne relève que les 5 entrées chi. Cette base est antérieure à la publication. Elle ne départage donc pas 1.26.10 et 1.26.11, et aucun scan ne servira de preuve dans ce jalon.
- **Pas de nouvel épinglage :** nixos-26.05 est encore en 1.26.10 (`pkgs/development/compilers/go/1.26.nix`, lu le 27/11). Déplacer l'épinglage de nixpkgs ne servirait à rien.

## Ce qui est fait

- **Recette :** [b18/flake.nix](../b18/flake.nix) est une copie de `b15/flake.nix`. La seule différence est la surcouche `go_1_26` : version 1.26.11 et source `https://go.dev/dl/go1.26.11.src.tar.gz`. Son sha256, `d44101b0…e1969`, a été lu sur la liste go.dev et n'est contrôlé par rien d'autre.
- **Script :** [b17.sh](../b17.sh), paramétré (`DOSSIER=b18 NOM=b18`), avec les mêmes refus, les mêmes options et une provenance écrite par le même passage. La vue du cache exclut les narinfo des trois sorties de b18.
- **Sorties, d'après l'évaluation :**
  - `web` : `vx1fbc8p…`, le même chemin qu'en B15. Il est exclu de la vue, donc reconstruit une troisième fois.
  - `app` : `b0q4g0vp…`, nouveau.
  - image : `mdblp030…`, nouvelle.
  - Go : `sfgckzv0…-go-1.26.11`, nouveau.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| Q1 | La construction réussit dans un store neuf. L'ordre de grandeur est celui de B17 (518 dérivations), plus Go 1.26.11 et sa source. La durée n'est pas prédite | journal |
| Q2 | `web` a le même NarHash qu'en B15 ; `app` et l'image sont nouveaux, absents du cache | E4 |
| Q3 | Le nouveau binaire déclare `go1.26.11`, toujours `chi v5.2.3` et `CGO_ENABLED=0`, et il reste statique (0 `PT_INTERP`, 0 `DT_NEEDED`) | `go version -m`, `readelf` |
| Q4 | La provenance est écrite par le passage, avec ses contrôles (sujets, FOD égales aux sources listées, champs L1). Elle compte une source de plus que B17 (`go1.26.11.src.tar.gz`) | E6 |
| Q5 | Rien n'est publié ni signé, et `cache-openbao` n'est pas touché | relevé du cache avant et après |

## Après B18, pour mémoire

- **Ce qui devient périmé :** les narinfo signés en B16 (`app`, image) et les provenances de B16 et B17 décrivent des produits en Go 1.26.10. Publier et signer les nouveaux demandera un jeton fils de chaque rôle, donc un accord.
- **L'ancien cache :** rien n'est retiré de `cache-openbao`. Le retrait des anciens chemins est un choix séparé, et il n'annulerait pas leurs signatures (Nix n'a pas de révocation).
