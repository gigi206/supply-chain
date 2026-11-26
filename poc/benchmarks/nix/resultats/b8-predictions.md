# Jalon B8 : cache Nix signé, rempli depuis le store reconstruit de B7, prédictions avant passage

Choix du propriétaire (26/11/2026) : « Cache signé ». C'est sa demande de départ : ne pas tout reconstruire depuis zéro à chaque fois.

## Conditions

**Clé du cache.**
- Elle est générée pour le PoC (`nix key generate-secret`, nom `poc-nix-cache-1`).
- La clé secrète est un fichier 0600 sur l'hôte, dans `~/.cache/supply-chain-poc/nix-cache/secrets/`, hors du cluster et hors des constructions. C'est le même écart de PoC que la clé OpenPGP (ADR 0003, décision du 19/11/2026), avec les mêmes limites pour la production.
- La clé publique est épinglée dans le dépôt (`poc/benchmarks/nix/cache/cle-publique.txt`).
- `tools/secrets-depot.sh` apprend le nouveau dossier de secrets.

**Cache.**
- Un cache binaire local (`file://~/.cache/supply-chain-poc/nix-cache/cache`, compression zstd), rempli par `nix copy --all` depuis le store vierge de B7.
- Il contient donc tout : les 2 382 chemins, sources comprises.
- Pas encore de S3 ni de WORM (ADR 0006 à rédiger) : ce jalon ne demande aucune installation.

**Test de valeur.**
- Un second store vierge, qui ne fait confiance qu'à notre clé, avec pour seul substitut notre cache.
- `nix build ./b5#go` doit y obtenir le compilateur sans rien construire.

## Prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| N1 | `nix copy --all` du store de B7 vers le cache signé : nombre de narinfo, taille du cache | 2 382 narinfo, tous signés `poc-nix-cache-1` ; entre 1 et 3 G compressés (4,9 G dans le store) |
| N2 | `nix store verify` du cache (contenu et signatures), sur les 2 382 chemins | 0 erreur |
| N3 | Second store vierge, seul substitut notre cache, seule clé approuvée la nôtre : `nix build --dry-run ./b5#go` | **0 dérivation à construire** ; seuls la sortie `go-1.26.10` et sa fermeture d'exécution sont à télécharger |
| N4 | Construction réelle dans ce second store | Réussie sans aucune construction locale, en moins de 2 min ; chemin `…-go-1.26.10` identique à B7, NarHash `sha256-1ZTqqPzX…`, signature `poc-nix-cache-1` |
| N5 | Témoin : même second store, avec la clé de cache.nixos.org pour seule clé approuvée | Refus de substitution : aucune signature approuvée, donc Nix devrait tout reconstruire (`--dry-run` : 0 chemin à télécharger) |

## Additif avant le passage de rejeu (demandé par le conseiller)

N4 ne récupère que le produit fini : il ne prouve ni qu'une construction suivante réutilise la toolchain du cache, ni qu'on peut rejouer sans les origines.

| N° | Mesure | Prédiction |
|---|---|---|
| N6 | Store vierge, seul substitut notre cache, seule clé la nôtre : `nix build ./b5#go`, puis `nix build --rebuild ./b5#go` | Une seule dérivation construite (`go-1.26.10`), tout le reste substitué depuis notre cache ; aucune ligne « trying http » ; `--rebuild` réussit, donc la sortie reconstruite est identique |
| N7 | Réécriture du cache, ce qui intéresse le WORM : relancer `nix copy --all` sur le même cache, puis ajouter une signature à un chemin (`nix store sign`) | Le second `nix copy` ne réécrit aucun fichier (chemins déjà présents) ; `nix store sign` réécrit un seul fichier, le narinfo du chemin. Sous Object Lock, ce serait une nouvelle version de ce narinfo |
