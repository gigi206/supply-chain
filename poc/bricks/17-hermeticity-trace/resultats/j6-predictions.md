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

## Résultats (« j6 mais on peut compact avant ? », 2026-12-04T00:06:06Z)

Script [`j6-releve.sh`](../j6-releve.sh) commité avant le passage (`cf4d8d33`). Passage de 08:18:44Z à 08:18:56Z le 04/12, **code 0**, journal [`j6-releve.log`](j6-releve.log). Cinq prédictions tenues (Q1 à Q5, Q3 au sens lu) ; Q6 tenue en Mo décimaux seulement, l'unité n'étant pas fixée par la prédiction.

| N° | Verdict | Ce qui est lu |
|---|---|---|
| Q1 | **Tenue** | `crane digest` de `quay.io/cilium/tetragon:v1.8.0` : `sha256:5ed9088a…`, celui de J5 |
| Q2 | **Tenue** | `cosign verify` de l'index par digest, code 0 : une signature (`cosign container image signature`), digest signé égal à l'index, sujet `https://github.com/cilium/tetragon/.github/workflows/build-images-releases.yml@refs/tags/v1.8.0`, émetteur `https://token.actions.githubusercontent.com`, commit du workflow `a5a66783…` |
| Q3 | **Tenue, au sens lu** | `cosign verify` sur la variante amd64 `ecd2dc7d…` : code 10, « no signatures found ». Selon la branche fixée d'avance, cela ne prouve pas que la variante n'a aucune signature. Le résultat n'arrête rien : la variante amd64 est rattachée à la signature par l'index signé qui la cite (Q4) |
| Q4 | **Tenue** | L'index relu par digest a un sha256 recalculé égal à Q1 (`application/vnd.oci.image.index.v1+json`, 2 entrées) ; il cite `ecd2dc7d…` pour linux/amd64 (et `616ca090…` pour linux/arm64) |
| Q5 | **Tenue** | `crane pull --format oci` par digest : 15 blobs (13 couches, la configuration `18976367…`, le manifeste), chacun de sha256 égal à son nom ; 13 couches, **97 657 124 octets**, comme J5 ; chaque blob cité par le manifeste est présent |
| Q6 | **Tenue en Mo décimaux, unité non fixée par la prédiction** | Archive annotée `quay.io/cilium/tetragon:v1.8.0` et `quay.io/cilium/tetragon@sha256:ecd2dc7d…`, tar aux options de reproductibilité (`--sort=name --mtime=@0`, propriétaires à 0) : **97 679 360 octets**, soit 97,7 Mo décimaux, dans la fourchette, mais 93,2 Mio, sous la borne de 95, et `rke2.sh` comme `cilium.sh` affichent `du -m` (Mio) sous le libellé « Mo » ; sha256 `bf5fbd966c0addf04e35d247674eef0ce2b164607fec6943734d8601fbe73cba` |

**Configuration de cosign** (relevés hors script, après le passage, non journalisés) : la racine TUF de Sigstore a été écrite sous le `TUF_ROOT` de J6 (`tuf-repo-cdn.sigstore.dev`, 19 625 octets), effacé après lecture. Dans `~/.sigstore`, aucun fichier n'a été modifié après 08:18:00Z (compte : 0).

**Limite** : le journal garde le code de retour de cosign et les champs de la signature (type, digest, sujet, émetteur, ref, commit), pas la liste des contrôles que cosign affiche (journal de transparence, chaîne du certificat). Cette liste est partie avec les fichiers bruts effacés ; la relire demanderait une nouvelle requête externe, non faite.

**Ce qui reste** : l'archive est gardée dans `~/.cache/supply-chain-poc/17/j6/tetragon-amd64.tar` jusqu'à l'import sur `sc-build`. Le layout, l'index, les sorties de cosign et la configuration vide sont effacés. La reproductibilité de l'archive n'est pas mesurée (un seul tar).

**Écart** (relevé le 04/12 en préparant J7) : `shellcheck` a tourné sur `j6-releve.sh` avant le commit du script, sans avoir été annoncé (binaire installé, lecture locale, deux avertissements SC2088 sur un libellé voulu).

**Additif du 04/12, après J7** : l'archive a été importée puis retirée de `sc-build` par J7. Elle reste gardée sur l'hôte, puisque la retélécharger demanderait un nouvel accord nommé.
