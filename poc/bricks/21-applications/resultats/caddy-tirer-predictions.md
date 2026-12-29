# Étape B, première partie : tirer caddy (prédictions)

Écrites le 2026-12-29T16:41:28Z, avant toute requête. Script : [`caddy-tirer.sh`](../caddy-tirer.sh), essayé à sec sur un dépôt fabriqué, sans réseau (7 contrôles conformes). **Rien n'est lancé sans l'accord du propriétaire.**

## Règles fixées d'avance

- **Version** : le dernier tag `v2.x.y` sans suffixe, lu par `git ls-remote`. La valeur n'est pas connue ; elle n'est pas devinée ici.
- **Go** : 1.26.11, déjà sur l'hôte, celui de l'image de build de la plateforme (`8c11e856`). Aucune autre version n'est téléchargée.
- **Hôtes** : `github.com`, `proxy.golang.org`, `sum.golang.org`, et `storage.googleapis.com`, où Go s'est déjà connecté une fois pendant un tirage (F1 de la 03). Le script ne relève pas les connexions : cette liste vient de sa lecture et de F1.
- **Arrêts, avec une question au propriétaire** : `go.mod` demande un Go plus récent que 1.26.11 ; sous-modules git ; refus d'Hermeto. Le tag n'est jamais changé en silence.

## Prédictions

| N° | Attendu | Confiance |
|---|---|---|
| B-1 | Un tag stable existe, et le commit du clone est celui annoncé par GitHub | haute |
| B-2 | `git fsck` sans erreur | haute |
| B-3 | `go.mod` demande Go 1.26.x, sans directive `toolchain`, au plus 1.26.11 (lu le 10/12 à la tête du dépôt : `go 1.26.0`) | moyenne : le dernier tag peut différer de cette tête |
| B-4 | Hermeto fige les modules sans refus, sans télécharger de chaîne d'outils et sans changer `go.mod` ni `go.sum` | moyenne |
| B-5 | La fermeture tient sous 1 Gio, taille du volume actuel | moyenne |

**Relevés sans prédiction** : signature du tag et du commit (présence seulement), paquets `main`, usage de cgo, `package.json`, Dockerfile, taille des sources et de la fermeture.

## Ce que cette partie ne dit pas

- **La signature du tag n'est pas vérifiée** : il faudrait une clé, donc un téléchargement de plus à nommer. L'origine repose sur https vers GitHub.
- **Rien n'est construit.** La recette dépend de ce que montreront les sources : paquet principal, et façon dont caddy prend sa version. Ses prédictions seront écrites après cette lecture, avant la première construction.
- La construction se fera ensuite sans réseau, avec BuildKit 0.25.2 et l'image de build de la plateforme, présente sur l'hôte (`8c11e856`, trois blobs conformes à leur sha256). La plateforme emploie BuildKit v0.34.1 : l'égalité des digests entre les deux est mesurée pour `sample-app` (08), pas pour caddy.
