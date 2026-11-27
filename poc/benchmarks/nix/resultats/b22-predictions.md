# Jalon B22 : image non root de traefik (prédictions)

Écrites le 27/11/2026, avant toute construction. Suite de B21, sur « Ce que tu veux » : l'image distroless de traefik, sur le modèle de B19. La forme livrée de traefik (sans tableau de bord, archive de release ou reconstruction de l'interface) reste le choix du propriétaire. L'image ne la tranche pas.

## Recette

[b22/flake.nix](../b22/flake.nix) est celle de B21 à l'identique, avec un attribut `image` en plus :
- **`Entrypoint`** porte le binaire, et non `Cmd` comme en B19. Ainsi, un argument passé au conteneur (`podman run … version`, `args:` de Kubernetes) ne remplace pas le binaire.
- **`User`** vaut `65532:65532`. `/etc/passwd` et `/etc/group` sont des fichiers ordinaires, comme en B19.
- **`SSL_CERT_FILE`** désigne le bundle CA de nixpkgs. Ici il sert vraiment (backends TLS, ACME).
- **Pas d'`ExposedPorts`** : les ports se fixent au déploiement.
- **Pas de `/etc/traefik`**, ni d'autre configuration intégrée. Raison, lue dans la source de traefik et non mesurée :
  - `cmd/traefik/traefik.go` déclare les chargeurs dans cet ordre : fichier, drapeaux, puis variables d'environnement ;
  - la boucle de `paerser` (`cli/commands.go`, v0.2.2) s'arrête au premier qui réussit ;
  - un fichier de configuration présent par défaut ferait donc ignorer tous les drapeaux, et une variable `TRAEFIK_API_DASHBOARD=false` dans `Env` serait ignorée dès qu'un drapeau est passé.

**Conséquence :** l'image **ne peut pas** imposer `api.dashboard=false`. Ce réglage reste à poser au déploiement, comme B21 l'a établi.

**Mesure à sec** (19:31:30Z à 19:31:40Z, store neuf effacé ensuite, seul substitut `cache-openbao`) : 10 dérivations à construire et 106 chemins à substituer. Les 10 sont les 3 de traefik (`source`, `traefik-3.7.16-go-modules`, `traefik-3.7.16`), absent de `cache-openbao` puisque B21 n'a rien publié, et 7 pour l'image (`traefik-base.json`, `traefik-customisation-layer`, `excludePaths`, `layers.json`, `traefik-conf.json`, `stream-traefik`, `traefik.tar.gz`).

## Lancement

```
DOSSIER=b22 NOM=b22 CIBLES_B17="traefik image" systemd-run --user --unit nix-b22 --collect --same-dir -E PATH="$PATH" -E HOME="$HOME" -E DOSSIER -E NOM -E CIBLES_B17 poc/benchmarks/nix/b17.sh
```

Puis [b22-temoin.sh](../b22-temoin.sh), sur le store `nix-b22`, avec podman sans root et tout sur 127.0.0.1.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| I1 | Le passage construit les 10 dérivations de la mesure à sec et rien d'autre, sans aucun Go de la chaîne d'amorçage. 0 ligne vers `tarballs.nixos.org` | `b22.log` (E3) |
| I2 | traefik a le même chemin qu'en B21 (`c2wcny0d…-traefik-3.7.16`), le même NarHash dans les stores `nix-b21` et `nix-b22`, et un binaire de même sha256 (`38c90af8…`). C'est la reconstruction dans un second store que K6 de B21 ne mesurait pas (même hôte toujours) | `b22-temoin.log` (C1) |
| I3 | Configuration de l'image : `Entrypoint` égal au binaire du store, `User` « 65532:65532 », `Env` avec `SSL_CERT_FILE`, ni `Cmd` ni `ExposedPorts` | C2 |
| I4 | `passwd` et `group` en fichiers ordinaires, avec les comptes root et nonroot ; aucun `/etc/traefik` ; aucun shell | C2 |
| I5 | Chemins de store de l'image : `traefik-3.7.16`, `mailcap`, `tzdata`, `iana-etc`, `nss-cacert`, et rien d'autre | C2 |
| I6 | `podman run ID version` répond `Version: 3.7.16` : l'argument s'ajoute au binaire au lieu de le remplacer | C3 |
| I7 | Sous les durcissements (lecture seule, `--cap-drop=ALL`, no-new-privileges, ports sur 127.0.0.1), le traefik d'entrée tourne en UID 65532, d'après `podman top` et `/proc/<pid>/status` | C3 |
| I8 | Une requête relayée vers un second traefik de la même image, qui partage le réseau du premier et sert `/ping`, rend 200 avec « OK ». `/api/version` rend 200 avec 3.7.16. `/dashboard/` rend 404 avec `--api.dashboard=false` | C3 |
| I9 | Le journal du traefik d'entrée ne contient aucune ligne ERR | C3 |
| I10 | `exec /bin/sh` est refusé (pas de shell) | C3 |
| I11 | Sans aucun argument, traefik ouvre son point d'entrée par défaut `:80`. Je ne prédis pas s'il y parvient en 65532 sans capacités : état et première ligne d'erreur à mesurer | C3 |
| I12 | Conteneurs, images et étiquette `traefik:3.7.16` effacés à la fin | C4 |
| I13 | `nix build --rebuild` de l'image dans le store `nix-b22` rend une sortie identique | C5 |
| I14 | Provenance : autant de sources que la fermeture a de FOD ; deux sujets, `bin/traefik` et l'archive de l'image, de sha256 égaux aux fichiers | `b22.log` (E5, E6) |

**Ce que B22 ne fait pas :** ni publication, ni signature, ni pod sur le cluster. Que le cluster admette l'image sous le profil `restricted` reste à mesurer, sur accord, comme pour B19.
