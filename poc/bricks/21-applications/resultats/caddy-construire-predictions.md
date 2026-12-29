# Étape B, seconde partie : construire caddy (prédictions)

Écrites le 2026-12-29T16:45:19Z, après la lecture des sources tirées ([journal](caddy-tirer.log)) et avant toute construction. Script : [`caddy-construire.sh`](../caddy-construire.sh). Recette : [`Dockerfile`](../recettes/caddy/Dockerfile).

## Ce que montrent les sources (v2.11.9, commit `0d98caea`)

- Un seul paquet `main`, `./cmd/caddy` ; ni cgo, ni npm, ni `go generate`, ni sous-module, ni Dockerfile.
- **Version** : sans dépôt git, caddy affiche `unknown`, sauf si `CustomVersion` est fixée à la compilation. L'amont prévoit cette variable (`caddy.go`) : ses sources ne sont donc pas modifiées.
- **Étiquettes** : l'amont publie avec `nobadger,nomysql,nopgx` (`.goreleaser.yml`) ; la recette les reprend.
- L'amont publie depuis un petit projet à part (`caddy-build`) qui prend caddy comme dépendance. Ici, c'est le commit qui est construit : **notre binaire ne sera pas celui de l'amont**, et il ne lui est pas comparé.

**La version est un paramètre de la recette**, donné par la pipeline signée. Celle-ci change déjà à chaque version, puisqu'elle fixe l'empreinte de la fermeture. Écrite en dur, la version obligerait à signer aussi une tâche par version de caddy.

## Prédictions

| N° | Attendu | Confiance |
|---|---|---|
| B-6 | Entrées inchangées depuis le tirage ; image de build `8c11e856` conforme | haute |
| B-7 | Deux constructions réussies, même digest d'image, malgré deux chemins et deux jeux de dates | haute |
| B-7 | État de BuildKit sous 4096 Mo, taille du tmpfs de la tâche actuelle | moyenne |
| B-8 | Une couche, un fichier, utilisateur 65532 ; Go 1.26.11 sans cgo ; `caddy version` rend `v2.11.9` ; un fichier servi | haute |
| B-9 | Même binaire hors de BuildKit, avec deux processeurs et Go à un autre chemin | haute |
| B-10 | Sans la fermeture, la construction échoue faute de module | haute |

**Relevés sans prédiction** : durées, tailles, nombre de modules.

## Lecture prévue

- Digests différents : c'est le point d'arrêt de la fin de B. J'en cherche la cause avant toute suite.
- État de BuildKit au-dessus de 4096 Mo : la tâche signée de caddy devra avoir un autre volume que celle de `sample-app`.

## Limites connues avant de lancer

- **Image minimale** : pas de certificats racines, donc pas d'obtention de certificats HTTPS auprès d'une autorité publique ; pas de dossier inscriptible pour l'utilisateur 65532. Suffisant pour le seuil, pas pour un vrai service.
- **Notices de licence** de caddy et de ses modules non jointes à l'image : à traiter avant toute diffusion.
- BuildKit 0.25.2 ici, v0.34.1 dans la plateforme : l'égalité des digests n'est pas acquise pour caddy.
- Un seul hôte. Les deux constructions partagent le même noyau et le même processeur.

## Passage 2 : version de caddy visible au scan

Écrit le 2026-12-29T16:55:11Z, avant le passage 2.

**Pourquoi.** Au passage 1, l'image est reproductible, mais Syft n'y trouve pas la version de caddy (`UNKNOWN`). [Mesuré](caddy-grype.log) : une image de caddy v2.4.0 porterait 15 avis, tous invisibles. Quatre réglages [essayés](caddy-version-scan.log), deux conviennent :

| Réglage | Version dans le SBOM | Prix |
|---|---|---|
| V1 : option de Syft (lire le contenu du binaire) | v2.11.9 | change le scanner pour toutes les images (corrigé le 29/12 : c'est un script en ConfigMap, pas une tâche signée) |
| **V3 : recette sans `-trimpath`, avec `main.version`** | v2.11.9 | chemins de construction inscrits dans le binaire |

**V3 retenu pour ce passage** : il ne touche que la recette de caddy, pas encore signée. Le scanner reste tel quel.

| N° | Attendu | Confiance |
|---|---|---|
| B-7 | Deux constructions, même digest, différent de `abd91cbc` | haute |
| B-9 | Même binaire hors de BuildKit, **aux mêmes chemins** ; le passage 1 le tenait à d'autres chemins, V3 ne le permet plus | haute |
| B-11 | `v2.11.9` dans le SBOM, sans réglage du scanner | haute |
| Reste | Comme au passage 1 | haute |

## Passage 3 : seule la comparaison B-9 change

Écrit le 2026-12-29T16:57:21Z. Au passage 2, 15 OK et 2 KO, tous deux en B-9 : `go` lit `/proc/self/exe` et ma racine de comparaison n'avait pas de `/proc`. Défaut du banc, corrigé. Attendu : tout OK, et la même image qu'au passage 2, `df740531`.
