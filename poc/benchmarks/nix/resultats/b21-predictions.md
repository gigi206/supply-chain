# Jalon B21 : traefik 3.7.16 depuis hex0, sans tableau de bord (prédictions)

Écrites le 27/11/2026, avant toute construction. Choix du propriétaire : « Ce que tu veux », en réponse à la question sur l'ordre des restes de Nix. Sur avis du conseiller, le premier logiciel livré passe en premier, sous la forme qui garde la propriété « tout depuis les sources ».

## Constat qui fixe la forme

- **Recette de nixpkgs** (`pkgs/by-name/tr/traefik/package.nix` de la révision `0dc498bf`) : sa source est l'archive de release `traefik-v3.7.16.src.tar.gz`, avec pour commentaire « Archive with static assets for webui ». Je n'ai pas ouvert cette archive : que l'interface y soit déjà compilée vient de ce commentaire, et du fait qu'au commit git `webui/static` ne contient qu'un fichier d'avertissement (`DONT-EDIT-FILES-IN-THIS-DIRECTORY.md`).
- **Reconstruire l'interface :** `webui/yarn.lock` (yarn 4.18) tire vite 8, dont les liaisons natives Rust précompilées `@rolldown/binding-linux-x64-gnu` et `lightningcss-linux-x64-gnu`, plus `@unrs/resolver-binding-linux-x64-gnu`. C'est la graine Rust que B15 a retirée.
- **Mesure à sec de ce matin :** elle comptait 3 dérivations, mais K2 de B15 lit les noms des chemins du store. Elle ne pouvait donc pas voir du JS précompilé à l'intérieur d'une archive de sources.

**Forme retenue pour B21 :** une recette à nous ([b21/flake.nix](../b21/flake.nix)), qui reprend celle de nixpkgs avec trois différences :
- la source est le commit `af6d927c51191ae1df104aaf907793386b816c28`, que désigne l'étiquette légère `v3.7.16`, par `fetchFromGitHub`, avec le NAR `sha256-1O1xQBi5…` mesuré par `nix flake prefetch` ;
- la construction refuse tout `webui/static` autre que le seul fichier d'avertissement ;
- `vendorHash` reprend la valeur de nixpkgs.

Le reste ne change pas : la même révision de nixpkgs et la même surcouche que B19, et donc le même Go 1.26.11 (`sfgckzv0…-go-1.26.11`, chemin égal à celui de B19).

**Ce que B21 ne fait pas :** ni image, ni publication, ni signature, ni rien sur le cluster. L'archive telle quelle et la reconstruction de l'interface restent des choix du propriétaire, à faire avant toute publication.

## Lancement

`b17.sh` reçoit une variable `CIBLES_B17` (attributs à construire, `web app image` par défaut).

```
DOSSIER=b21 NOM=b21 CIBLES_B17=traefik systemd-run --user --unit nix-b21 --collect --same-dir -E PATH="$PATH" -E HOME="$HOME" -E DOSSIER -E NOM -E CIBLES_B17 poc/benchmarks/nix/b17.sh
```

Il construit dans un store neuf, avec pour seul substitut `cache-openbao`, et écrit la provenance du passage. Viennent ensuite [b21-controles.sh](../b21-controles.sh), puis `b17.sh` une seconde fois pour la reproductibilité, si K6 ne suffit pas.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| T1 | À sec (après 19:09:31Z, dans un store neuf effacé ensuite) : 3 dérivations à construire (`source`, `traefik-3.7.16-go-modules`, `traefik-3.7.16`) et 88 chemins substitués. Le passage réel construit les mêmes 3 et rien d'autre, sans aucun Go de la chaîne d'amorçage | `b21.log` (E3) |
| T2 | L'empreinte de la source est acceptée par la FOD : le NAR de `fetchFromGitHub` est égal à celui de `nix flake prefetch` | `b21.log` |
| T3 | `vendorHash` : soit égal à celui de nixpkgs, ce que je prédis puisque `go.mod` et `go.sum` sont les mêmes au commit et dans l'archive ; soit en écart, ce qui veut dire réépingler la valeur mesurée et relancer, pas un échec du jalon | `b21.log` |
| T4 | Le garde de `webui/static` passe, `go generate` réussit dans le bac à sable, et le binaire est construit | `b21.log` |
| T5 | K1 : binaire statique, sans interpréteur ELF | `b21-controles.log` |
| T6 | K2 : `Version: 3.7.16`, le nom de code du Makefile, `Go version: go1.26.11` | idem |
| T7 | K3 : le fichier d'avertissement est embarqué (1 occurrence ou plus), et aucune trace d'un build vite (0) | idem |
| T8 | K4 : la requête relayée rend 200 avec « temoin B21 ». `/api/version` rend 200 avec 3.7.16. `/dashboard/` ne rend pas de tableau de bord : le code est à mesurer, je n'en promets aucun | idem |
| T9 | K5 : 0 nom suspect, un seul `hex0-seed`, 0 ligne NONSOURCE | idem |
| T10 | K6 : `nix build --rebuild` du binaire rend une sortie identique | idem |
| T11 | La provenance (E5 et E6 de `b17.sh`) liste autant de sources que la fermeture a de FOD. Le sujet `bin/traefik` a un sha256 égal au fichier | `b21.log` |

## Additif du 27/11/2026 : second passage de contrôle (avant de l'écrire)

Le conseiller relève deux trous après le premier passage. Le journal de traefik n'est pas lu par K4, et le motif de K5 n'a été appliqué qu'aux chemins d'un store surtout substitué. Le second passage est [b21-controles-2.sh](../b21-controles-2.sh), sur le même store, en lecture seule, sur la boucle locale.

| N° | Prédiction |
|---|---|
| T12 | `api.dashboard` vaut `true` par défaut quand l'API est activée. Avec `--api.dashboard=false`, `/dashboard/` rend 404 et `/api/version` rend toujours 200. Avec la valeur par défaut, `/dashboard/` rend 500, comme au premier passage |
| T13 | Le journal de traefik, gardé, ne contient aucune ligne ERR, à part peut-être une ligne liée à `/dashboard/` dans le cas par défaut (à mesurer) |
| T14 | Le motif de K5, appliqué aux noms de la fermeture des dérivations de `traefik` (`.drv` compris), ne trouve aucun nom Rust, `bootstrap-tools`, `busybox` ni `linux-amd64`. `hex0-seed` y figure une fois |
