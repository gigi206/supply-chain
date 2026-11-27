# Jalon B19 : image non root (prédictions)

Écrites le 27/11/2026, avant la construction. Choix du propriétaire : « Non root d'abord ».

## Constats préalables (lecture de `poc/sample-app/main.go`)

- **Port :** le binaire écoute sur `ADDR`, `:8080` par défaut. C'est au-dessus de 1024, donc l'exécution non root n'est pas gênée.
- **TLS sortant :** il n'y en a aucun, ni client HTTP, ni fuseau horaire. Le bundle CA n'est donc pas nécessaire au fonctionnement.

## Ce qui change

[b19/flake.nix](../b19/flake.nix) est une copie de `b18`. Seule l'image change, et l'évaluation donne `app` (`b0q4g0vp…`) et `web` (`vx1fbc8p…`) identiques à B18.

- **Utilisateur :** `config.User = "65532:65532"`, en numérique, pour qu'un contrôle `runAsNonRoot` puisse le lire.
- **Comptes :** `/etc/passwd` (root et nonroot 65532) et `/etc/group`, écrits par `extraCommands` dans la couche de personnalisation.
- **Bundle CA :** celui de nixpkgs (`cacert` 3.131.1), désigné par `SSL_CERT_FILE` dans `config.Env`. Il est présent mais non exercé par ce binaire, et il est retirable.
- **Port déclaré :** `ExposedPorts` déclare `8080/tcp`.

## Ordre

1. **Itération :** [b19-temoin.sh](../b19-temoin.sh) construit l'image dans le store de B18, où il ne reste que 7 dérivations. Puis il l'exécute avec podman 5.7.0 sans root, à côté de l'image b18 qui sert de témoin.
   - Ce store reçoit donc des chemins b19, et **rien n'est publié depuis lui**.
   - C'est la première exécution du binaire construit par Nix.
2. **Construction de référence :** une fois la recette commitée, une construction complète `DOSSIER=b19 NOM=b19 b17.sh` écrit la provenance de l'image qui sera publiée. Durée de l'ordre de B17 et B18 (environ 82 min), parce que les sorties intermédiaires ne sont pas dans le cache.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| N1 | L'image b19 se construit dans le store de B18 en 7 dérivations | C1 |
| N2 | La configuration porte `User` « 65532:65532 », `8080/tcp` et `SSL_CERT_FILE` vers le bundle | C2 |
| N3 | `/etc/passwd` et `/etc/group` sont des fichiers ordinaires (et non des liens vers le store), avec les comptes root et nonroot | C2 |
| N4 | L'image ne contient aucun shell. Ses chemins de store sont ceux de B18 plus `nss-cacert` (le bundle) | C2 |
| N5 | Témoin b18 : le processus tourne en UID 0 (root) dans le conteneur, et `/version` répond `1.0.0` | C3 |
| N6 | b19 : le processus tourne en UID 65532 dans le conteneur, sous lecture seule, sans capacités et en no-new-privileges. `/version` répond `1.0.0`, et `/` est égal à `index.html` de `web` | C3 |
| N7 | `exec /bin/sh` dans b19 est refusé | C3 |
| N8 | Conteneurs et images effacés, aucune étiquette `sample-app:1.0.0` laissée | C4 |
| N9 | La construction de référence redonne exactement le NarHash de l'image du store d'itération | `b19.log`, E1 et NarHash |

## Limites connues avant la mesure

- **Admission par le cluster :** podman montre que l'image tourne en 65532, pas que le cluster l'admet sous le profil `restricted`. Un pod d'essai demanderait un accord, plus tard.
- **Inchangé :** les 5 entrées chi restent, et aucun scan n'est probant (base Grype de l'hôte du 2026-11-04).
