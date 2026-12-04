# Brique 15, K3 : prédictions (écrites avant la question)

Écrites le 04/12/2026, après la vérification des signatures de Rook, avant toute question sur K3 et avant le script. K3 n'est pas accordé. Le script (`k3-images.sh`, script frère) sera écrit après l'accord et commité avant le passage ; il reprendra le modèle de `miroir()` et `auth_zot()` de la 08 ([`commun.sh`](../../08-trust-plane/commun.sh), lignes 49 à 66), sans charger ce fichier.

## Choix de la session : manifestes linux/amd64 seuls

Le nœud de l'essai est en amd64 ; les deux digests de Rook (index et amd64) sont vérifiés ; la moitié arm64 n'a jamais été mesurée et les 14 Go libres de `sc-stockage` sont partagés avec le vrai Zot et Forgejo ; l'essai est dimensionné pour le test. La 08 a deux précédents : manifestes amd64 seuls (Tekton, [README de la 08](../../08-trust-plane/README.md), ligne 285) et image entière avec ses bundles de signature (OpenBao, ligne 139). K2 a été rendu de nouveau avec les digests amd64 (passage 4, 0 échec).

## Ce que K3 ferait, s'il est accordé

1. **Rook** : `docker.io/rook/ceph@sha256:bf09f463…` (manifeste amd64, format Docker schéma 2) **et ses 2 referrers** (bundles Sigstore, option `-r` d'`oras cp`), copiés par un cache OCI local (`~/.cache/supply-chain-poc/15/k3`, hors git, pas `/tmp`) puis dans le vrai Zot sous `amont/rook/ceph`, par digest.
2. **Ceph** : `quay.io/ceph/ceph@sha256:b2f0255d…` (manifeste amd64 de `v20.2.5`, sans signature trouvée à J3) copié de même sous `amont/ceph/ceph`.
3. **Relecture** : digest de chaque manifeste dans Zot, referrers de la copie de Rook, puis `cosign verify` de la copie dans Zot avec l'identité exacte, le cache TUF de la vérification (`15/kv`) et la CA du PoC.
4. **Place** : `df` de `/var/lib/zot` sur `sc-stockage` avant et après, par ssh en lecture, sans sudo.

Compte d'écriture de Zot : `poc-ecriture`, comme `miroir()` de la 08 (fichier d'accès écrit en 0600 dans le cache ; mot de passe lu par le script seulement). Zot joint depuis l'hôte par `192.168.161.13:5000`.

Hôtes : `auth.docker.io`, `index.docker.io` et `registry-1.docker.io`, `production.cloudfront.docker.com` (blobs de `docker.io`) ; `quay.io` et l'hôte de stockage vers lequel il redirige les couches (**nom non lu**) ; le vrai Zot ; `sc-stockage` par ssh. Environ **1,11 Go** téléchargés (couches amd64 relevées par K1), autant écrits dans Zot.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| X1 | Zot accepte le manifeste Docker schéma 2 de Rook et le garde sous le même digest (`bf09f463…`) | moyenne |
| X2 | Le manifeste amd64 de Ceph est copié sous le même digest (`b2f0255d…`) | haute |
| X3 | Les 2 bundles Sigstore de Rook sont copiés et l'API des referrers de Zot les liste pour `bf09f463…` | moyenne |
| X4 | `cosign verify` de la copie dans Zot réussit avec l'identité exacte (la signature vise le digest, pas le nom du dépôt) | basse |
| X5 | La place libre de `/var/lib/zot` baisse d'environ 1,1 Go | moyenne |
| X6 | Aucun blob d'une autre plateforme n'est copié | haute |

**X1 et X3 comptent le plus** : X1 dit si K2 tient tel quel ; X3 et X4 si la signature de Rook reste vérifiable dans Zot, et pas seulement à la source.

## Ce que K3 ne mesure pas

- Le tirage de ces images par un nœud (K5).
- L'image de Ceph reste sans signature : seule son empreinte est vérifiée.
- Aucun objet du cluster n'est touché.

## Résultats (« Lance K3 », 2026-12-04T20:02:39Z ; passage de 20:03:42Z à 20:04:15Z, code 0, 0 contrôle en échec)

Journaux : [`place_avant`](k3-place_avant.log), [`copie`](k3-copie.log), [`relecture`](k3-relecture.log), [`place_apres`](k3-place_apres.log), par [`k3-images.sh`](../k3-images.sh), commité avant le passage (`3b5984fa`). D'un trait, sans reprise.

| N° | Tenue ? | Mesure |
|---|---|---|
| X1 | **Tenue** | `amont/rook/ceph@sha256:bf09f463…` relu en anonyme sous le même digest, type `application/vnd.docker.distribution.manifest.v2+json` : Zot garde le format Docker |
| X2 | **Tenue** | `amont/ceph/ceph@sha256:b2f0255d…` relu sous le même digest, type OCI |
| X3 | **Tenue** | Les 2 bundles Sigstore de Rook (`0e728dcc…`, `dd20667b…`) sont listés par l'API des referrers de Zot pour `bf09f463…` |
| X4 | **Tenue** | `cosign verify` de la copie dans Zot : code 0, 2 signatures vérifiées, digest signé égal ; racine de confiance prise dans le cache de la vérification (`--trusted-root`) ; seul hôte nommé par cosign en mode verbeux : le vrai Zot (et `sigstore.dev`, URI de type dans la sortie). La signature vise le digest : elle reste vérifiable hors de `docker.io` |
| X5 | **Tenue** | Place libre de la partition de `/var/lib/zot` (`/` de `sc-stockage`) : 14 440 931 328 puis 13 328 879 616 octets, soit **1 112 051 712 octets (1,11 Go)** de moins ; **13,3 Go libres** après K3 |
| X6 | **Tenue** | Manifestes amd64 seuls : 8 couches pour Rook, 3 pour Ceph ; aucun index dans les caches |

**Durées** : Rook, 11 s de `docker.io` vers le cache (15 blobs, 565 556 261 octets, referrers compris) et 8 s vers Zot ; Ceph, 8 s de `quay.io` vers le cache (5 blobs, 545 185 299 octets) et 5 s vers Zot.

**Ce qui n'est pas relevé** : les hôtes réellement joints par `oras` pendant les téléchargements (pas de mode verbeux), dont le nom de l'hôte de stockage de `quay.io`. Les caches OCI restent dans `~/.cache/supply-chain-poc/15/k3/oci` (1,11 Go, hors git).
