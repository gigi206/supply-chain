# Brique 15, vérification des signatures de Rook : prédictions (écrites avant la question)

Écrites le 04/12/2026, après la lecture des referrers, avant toute question sur cette vérification et avant le script. Elle n'est pas accordée. Le script (`kv-verifier.sh`, script frère) sera écrit après l'accord et commité avant le passage, sur le modèle de [`j6-releve.sh`](../../17-hermeticity-trace/j6-releve.sh) de la 17.

## Pourquoi

La lecture des referrers a trouvé deux signatures cosign sans clé sur l'index de `docker.io/rook/ceph:v1.21.3` et deux sur son manifeste amd64, toutes de l'identité `https://github.com/rook/rook/.github/workflows/push-build.yaml@refs/tags/v1.21.3`. Rien n'est vérifié. La règle du propriétaire demande de vérifier les signatures qui existent : à faire **avant K3**.

**Ancrage de l'identité.** À la 17, l'identité venait de la documentation de Tetragon. Rook ne documente pas de signature (relevé Rook, V7). L'identité ne peut donc venir que du certificat lui-même ; ce qui l'ancre : le fichier `.github/workflows/push-build.yaml` existe dans l'arbre de `rook/rook` à `v1.21.3` gardé par le relevé Rook (blob `eb0e0f0b…`, lu en local), et la vérification exigera cette identité **exacte** et l'émetteur OIDC de GitHub Actions. Lire ce workflow dirait en plus s'il signe bien cette image.

## Ce que la vérification ferait, si elle est accordée

1. **`cosign verify`** (cosign 3.1.4, `mise.toml`), par digest, de l'index (`3956e9b9…`) et du manifeste amd64 (`bf09f463…`), avec l'identité exacte ci-dessus et l'émetteur OIDC de GitHub Actions ; un **témoin négatif** avec une identité fausse (étiquette `v1.21.2`). Configuration Docker vide, cache TUF neuf dans le dossier de l'étape (`TUF_ROOT`), variables de Sigstore retirées, comme à la 17. Sortie résumée sans certificat.
2. **Lecture de `push-build.yaml`** à `v1.21.3` par `api.github.com` (blob `eb0e0f0b…` de l'arbre gardé ; `gh` sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire) : lignes qui citent `cosign`, `sigstore`, `sign` et `rook/ceph`.

Hôtes : `docker.io` en anonyme, par `auth.docker.io` et `registry-1.docker.io` (relevés pour `oras` à K1 ; cosign passe par une autre bibliothèque et peut joindre aussi `index.docker.io`, non relevé) ; Sigstore : racine TUF (`tuf-repo-cdn.sigstore.dev`, cache écrit sous ce nom à la 17) et journal de transparence (`rekor.sigstore.dev`) si cosign le joint ; `api.github.com`. Les hôtes réellement joints seront relevés dans le journal quand cosign les nomme.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| W1 | `cosign verify` de l'index par digest, identité exacte et émetteur de GitHub Actions : code 0. L'émetteur est imprimé comme un verdict d'égalité à la valeur attendue (son nom d'hôte porte le motif masqué par le filtre des journaux) ; jusque-là, il est déduit, pas mesuré | haute |
| W2 | Même chose pour le manifeste amd64 : code 0 | haute |
| W3 | Avec l'identité fausse (`@refs/tags/v1.21.2`), `cosign verify` échoue **pour l'identité** (message d'erreur classé : identité refusée, ou autre cause). W3 ne compte que si W1 réussit dans le même passage : un code non nul vaut aussi pour un réseau coupé ou un bundle introuvable | haute |
| W4 | `push-build.yaml` à `v1.21.3` contient une étape de signature cosign qui vise les images de Rook sur `docker.io` | moyenne |
| W5 | cosign joint la racine TUF de Sigstore (cache neuf rempli) | haute |

**W1 et W3 comptent le plus** : W1 dit si l'image peut entrer dans Zot comme une image signée et vérifiée ; W3 que la vérification refuse vraiment une autre identité.

## Ce que la vérification ne mesure pas

- La copie dans Zot (K3) et la survie du digest.
- L'image de Ceph (aucune signature trouvée à J3).
- Ce que le workflow construit réellement (aucune provenance SLSA trouvée parmi les referrers).
