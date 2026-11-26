# Jalon B6 : construction réelle de la chaîne Go de B5 (avec les substituts du stdenv), prédictions avant passage

Première construction réelle, après [B5](b5.md). Le propriétaire a demandé d'avancer (« On attend quoi ? On avance ? »).

**Portée** : `nix build ./b5#go`, donc le compilateur seul, sans `sample-app` : aucune empreinte du projet ne part vers le cache public.
- Le stdenv, gccgo 15.3.0 et les autres dépendances viennent de **cache.nixos.org**, signés par la clé `cache.nixos.org-1` de l'hôte. C'est l'option (a) de B5 : elle teste l'amorce Go seule, pas « tout depuis hex0 ».
- On construit localement les trois `go-amorce` (1.20.14, 1.22.12, 1.24.13) puis `go-1.26.10`.

**Prix mesuré à sec** (`nix build --dry-run`, 17:38:36Z) :
- **avec les substituts** : 4 dérivations à construire, 60 chemins à télécharger (380,0 Mio, 1 012,7 Mio décompressés) ;
- **sans substitut** : 964 dérivations à construire.

Espace libre : 66 G sur `/`, 51 G sur `/home`.

**Contrôle préalable** : dans `cc-wrapper`, le gccgo enveloppé expose `bin/go` (`go-wrapper.sh`). `GOROOT_BOOTSTRAP` sur le paquet gccgo est donc cohérent.

## Prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| K1 | `go-amorce-1.20.14` construit par gccgo (go1.18) | Réussite. C'est le maillon le plus incertain : s'il casse, ce sera ici |
| K2 | `go-amorce-1.22.12` puis `go-amorce-1.24.13` | Réussite |
| K3 | `go-1.26.10` (recette de nixpkgs, amorcé par `go-amorce-1.24.13`) | Réussite |
| K4 | Comparaison de notre `go-1.26.10` avec celui de nixpkgs (amorcé par le binaire go.dev, tiré de cache.nixos.org), fichier par fichier, après remplacement du chemin de store de chaque sortie par un même motif | **Identiques** pour tous les fichiers, aux chemins de store près. Go annonce des toolchains reproductibles indépendamment de l'amorce depuis Go 1.21 ; cette affirmation n'a pas été relue dans une source |
| K5 | Durée totale (horloge, `date -u` au début et à la fin) | Pas de prédiction chiffrée |

## Ce que B6 ne dit pas

- Rien sur « tout depuis hex0 » : le stdenv et gccgo sont substitués.
- Rien sur `sample-app` ni sur l'image.
