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

## Résultats (« Vérifie », 2026-12-04T19:53:21Z ; passage de 19:54:14Z à 19:54:28Z ; étape `signature` repassée de 19:55:16Z à 19:55:28Z)

Journaux : [`signature`](kv-signature.log) (premier passage gardé : [`kv-signature-passage1.log`](kv-signature-passage1.log)), [`workflow`](kv-workflow.log), par [`kv-verifier.sh`](../kv-verifier.sh), commité avant le passage (`d9a9d609`). cosign v3.1.4 ; aucun certificat imprimé.

**Faux KO au premier passage, défaut du script** : la sortie JSON de cosign 3.1.4 ne porte que les champs `critical` (type, digest, référence), ni émetteur ni sujet ; le verdict d'égalité de l'émetteur lisait des champs absents et concluait « différent ». Remplacé par un **témoin négatif d'émetteur** (W1b : identité exacte, émetteur `https://accounts.google.com`), commité avant le passage 2 (`c667de0d`) ; motif des refus imprimé. Le premier passage avait déjà donné W1 et W2 à code 0, W3 refusé.

| N° | Tenue ? | Mesure |
|---|---|---|
| W1 | **Tenue** | Index `3956e9b9…` : code 0, **2 signatures vérifiées**, type `cosign/sign/v1`, digest signé égal à l'index. **W1b** : avec un faux émetteur, refus « expected issuer value » : l'émetteur de GitHub Actions exigé à W1 est bien contrôlé par cosign (mesuré par ce témoin, la valeur n'étant pas dans la sortie) |
| W2 | **Tenue** | Manifeste amd64 `bf09f463…` : code 0, 2 signatures vérifiées, digest signé égal |
| W3 | **Tenue** | Identité `@refs/tags/v1.21.2` : code 1, motif « expected SAN value … v1.21.2, got … v1.21.3 » ; compté, W1 ayant réussi dans le même passage |
| W4 | **En partie** | `push-build.yaml` (empreinte git conforme au blob `eb0e0f0b…`, 109 lignes) installe cosign (`sigstore/cosign-installer`, épinglé par commit, v4.1.2) et a une permission masquée par le filtre du journal (motif « token », sans doute celle du jeton OIDC) ; **aucune commande `cosign sign`** : la construction et la publication passent par `tests/scripts/build-release.sh`, non lu |
| W5 | **Tenue** | Cache TUF neuf rempli au premier passage (6 fichiers sous `tuf-repo-cdn.sigstore.dev`) ; `~/.sigstore` non utilisé |

**Hôtes nommés par cosign en mode verbeux** (noms seulement) : `auth.docker.io`, `index.docker.io`, `production.cloudfront.docker.com`, et `sigstore.dev` (10 occurrences, sans doute les URI de type dans la sortie, pas forcément un hôte joint). `rekor.sigstore.dev` n'apparaît pas : les bundles portent leur entrée du journal et se vérifient sans le joindre (lecture de la session). **Écart** : `production.cloudfront.docker.com`, vers lequel `docker.io` redirige les blobs, n'était pas nommé dans la question ; la lecture des referrers (`oras blob fetch`) l'a sans doute joint aussi, sans relevé. `tuf-repo-cdn.sigstore.dev` n'apparaît pas dans le passage verbeux, le cache étant déjà rempli ; il a été joint au premier passage (dossier du cache).

**Conclusion** : l'image de l'opérateur Rook (index et manifeste amd64) est **signée par le workflow de release de `rook/rook` à `v1.21.3`, et la signature est vérifiée** ; l'identité n'est ancrée que par le certificat et par la présence du workflow dans l'arbre de l'étiquette (Rook ne documente pas sa signature). L'image de Ceph reste sans signature trouvée (J3) : réserve.
