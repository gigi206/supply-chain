# Jalon B7 : tout reconstruire depuis hex0, compilateur Go compris, prédictions avant passage

Objection du propriétaire, le 26/11/2026, sur B6 : « stdenv et gccgo sont pris dans le cache public cache.nixos.org. On devait tout reconstruire, non ? » C'est exact. B6 n'était qu'un contrôle rapide de la chaîne Go. B7 est la reconstruction complète.

## Conditions

- **Cible** : `./b5#go`, le compilateur Go 1.26.10 amorcé par gccgo, celui qui compile les binaires statiques.
- **Store vierge, séparé de celui de l'hôte** : `--store local?root=~/.cache/supply-chain-poc/nix-b7/racine`. Sans cela, Nix réutiliserait les chemins déjà valides dans le store de l'hôte, venus de cache.nixos.org.
- **Aucun substitut** (`--option substituters ''`) : aucun binaire construit par d'autres n'entre.
- **Seuls téléchargements** : les sources, des dérivations à sortie fixée (FOD), chacune vérifiée par son empreinte. La seule graine binaire est `hex0-seed` (B5, C4).
- **Prix à sec** (B6, 17:38:36Z) : 964 dérivations à construire pour `.#go` sans substitut.
- Le store vierge est sur `/home`, qui a 51 G libres au relevé de 17:38.

## Prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| L1 | Construction complète de `./b5#go` dans le store vierge, sans substitut | Réussite. Un échec possible viendrait d'un test de paquet sensible à l'environnement, ou d'un téléchargement de source indisponible |
| L2 | Contenu de `go-1.26.10` : NarHash du store vierge (tout depuis hex0) face à celui de B6 (stdenv et gccgo de cache.nixos.org). Même dérivation, donc même chemin de sortie | **Identique.** Go annonce des toolchains reproductibles indépendamment de l'amorce ; cette affirmation n'a pas été relue dans une source |
| L3 | NarHash de `gccgo-15.3.0` : store vierge face au store de l'hôte (cache.nixos.org) | Pas de prédiction ferme : gcc n'est pas réputé reproductible bit à bit dans nixpkgs |
| L4 | Durée (horloge) et taille du store vierge à la fin | Pas de prédiction chiffrée |
