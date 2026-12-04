# Brique 17, J6 : vérification et téléchargement de l'image de Tetragon (prédictions écrites avant la question)

Écrites le 04/12/2026, après J5, avant toute requête. Commitées avant la question.

## Ce que J6 fait

Requêtes externes : `quay.io` (manifestes et couches, en anonyme), le stockage vers lequel `quay.io` redirige les couches (nom non lu), et Sigstore pour la vérification sans clé (racine TUF de Sigstore ; journal de transparence si la signature n'embarque pas sa preuve). Aucun identifiant du propriétaire ne sort : `DOCKER_CONFIG` pointe une configuration de registre vide pour `crane` comme pour `cosign`, et le cache TUF de cosign est placé dans le dossier de J6 (`TUF_ROOT`), effacé après. Outils épinglés dans `mise.toml` : `cosign` 3.1.4 et `crane` 0.20.6.

Dossier de travail : `~/.cache/supply-chain-poc/17/j6` (pas le scratchpad, qui est sous `/tmp`). L'archive y est gardée jusqu'à l'import sur `sc-build`, qui fera l'objet d'une question à part. J6 ne fait ni ssh, ni import, ni pod.

Étapes, dans cet ordre ; tout KO arrête la suite et rend un code non nul (J4 et J5 ont rendu 0 malgré un arrêt) :

1. **Recoupement de l'index** : digest de `quay.io/cilium/tetragon:v1.8.0` lu dans l'en-tête du registre (`crane digest`), comparé à celui de J5.
2. **Vérification avant tout téléchargement** : `cosign verify` sur l'index **par digest**, jamais par l'étiquette, avec l'identité exacte de `verify.md` (lignes 23 à 26) où `<release tag>` vaut `v1.8.0`, et l'émetteur `https://token.actions.githubusercontent.com`. Un KO arrête tout tirage de couche.
3. **Chaîne jusqu'au pod** : l'index signé est relu par digest, son sha256 recalculé, et il doit citer la variante linux/amd64 `ecd2dc7d…`. La variante amd64 est soumise elle aussi à `cosign verify`, pour information (son résultat n'arrête rien).
4. **Téléchargement** : `crane pull --format oci` de la variante amd64 par digest, comme la fonction `archive` de la 08b ([`rke2.sh`](../../08b-rke2/rke2.sh), lignes 53 à 63). Chaque blob est recalculé (sha256 égal à son nom), le manifeste aussi, et la somme des couches comparée à J5.
5. **Archive** : le layout est annoté par étiquette et par digest (`io.containerd.image.name`), comme `rke2.sh` le fait pour local-path, puis mis en tar reproductible (`--sort=name --mtime=@0`). Son sha256 est noté. Le pod d'essai citera `quay.io/cilium/tetragon@sha256:ecd2dc7d…` avec `imagePullPolicy: Never`, pour qu'un digest qui ne survivrait pas à l'import ne déclenche jamais un tirage depuis `quay.io`.

## Prédictions

| N° | Prédiction | Sur quoi elle repose |
|---|---|---|
| Q1 | Le digest lu dans l'en-tête du registre est `sha256:5ed9088a1582131d71b06c98e0d549a37a71ae63ab13aabefc7a47553c822a9d`, celui de J5 | J5, calculé sur les octets rendus par `crane` |
| Q2 | `cosign verify` de l'index par digest réussit avec l'identité `https://github.com/cilium/tetragon/.github/workflows/build-images-releases.yml@refs/tags/v1.8.0` | `verify.md`, lignes 23 à 26 ; la valeur de `<release tag>` est une prédiction |
| Q3 | La variante amd64 n'a pas de signature propre : `cosign verify` sur `ecd2dc7d…` échoue | Habitude de signer l'index seul ; non lu |
| Q4 | L'index relu cite `ecd2dc7d…` pour linux/amd64, et son sha256 recalculé égale Q1 | J5 |
| Q5 | Les 13 couches font 97 657 124 octets, et chaque blob a un sha256 égal à son nom | J5 |
| Q6 | L'archive fait entre 95 et 100 Mo (couches compressées, configuration et manifestes) | J5 |

**Branches d'échec, fixées d'avance**
- Identité différente de Q2 : J6 s'arrête. L'identité n'est pas élargie sans le propriétaire (ni expression régulière, ni autre dépôt).
- « Aucune signature trouvée » ne prouve pas que l'image n'est pas signée : la porte Kyverno a mesuré que cosign 3.1.4 tait une attestation qu'il ne sait pas lire. J6 s'arrête alors, et le constat est rapporté sans conclusion.
- Recoupement Q1 ou chaîne Q4 en écart : J6 s'arrête avant le téléchargement.
