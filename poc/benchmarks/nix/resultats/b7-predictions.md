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

## Additif avant le second passage : sources instables

Le premier passage (17:49:44Z) a échoué en 30 s, sur une **source** et non sur une construction. L'archive tinycc `https://repo.or.cz/tinycc.git/snapshot/cb41cbfe717e4c00d7bb70035cda5ee5f0ff9341.tar.gz` est générée à la demande par la forge et ne correspond plus à l'empreinte inscrite dans nixpkgs : attendu `sha256-MRuqq3TKcfIahtUWdhAcYhqDiGPkAjS8UTMsDE+/jGU=`, reçu `sha256-jLHDxBbO47Mg2N06aU2Ba5hlpC4c4lT7zJvkDTXd9UA=`. Hydra ne le voit pas, car il sert cette source depuis son cache.

**Second passage, en deux temps, avant toute construction :**
1. **S1** : télécharger toutes les sources (FOD) de la fermeture de `./b5#go` dans le store vierge, sans substitut ni miroir, avec `--keep-going`, et compter celles qui échouent.
2. **S2** : retenter les seules sources en échec avec `hashed-mirrors = http://tarballs.nixos.org/`. C'est le miroir de nixpkgs indexé par empreinte : il ne sert que des sources, et Nix vérifie chaque fichier contre l'empreinte du verrou de nixpkgs. Ce n'est pas un substitut de construction.

| N° | Prédiction |
|---|---|
| S1 | Entre 1 et 5 sources en échec, toutes des archives générées à la demande par une forge (`snapshot`, `archive`) |
| S2 | Toutes récupérées par le miroir indexé par empreinte |
