# Brique 15, lecture des referrers de Rook : prédictions (écrites avant la question)

Écrites le 04/12/2026, après K2, avant toute question sur cette lecture et avant le script. La lecture n'est pas accordée. Le script (`kr-referrers.sh`, script frère) sera écrit après l'accord et commité avant le passage.

## Pourquoi

K1 a compté **2 referrers OCI** sur l'index de `docker.io/rook/ceph:v1.21.3` (`sha256:3956e9b9…`) sans les lire, et aucune étiquette d'objet cosign pour ce digest. La règle du propriétaire demande de vérifier les signatures quand elles existent : il faut savoir ce que sont ces referrers **avant K3** (copie des images dans Zot).

## Ce que la lecture ferait, si elle est accordée

Par `oras` 1.3.6 sans identifiants, vers `docker.io` seul (hôtes relevés par K1 : `auth.docker.io` et `registry-1.docker.io`), en lecture : liste des referrers de l'index et du manifeste amd64 (`bf09f463…`), manifeste de chaque referrer (type d'artefact, types des couches, tailles), puis, pour une couche Sigstore, **les seuls champs utiles** tirés du blob par `jq` : type de média du bundle, type de contenu signé, sujet (digest), et, s'il y a un certificat, son identité (SAN) et son émetteur OIDC lus par `openssl` **sans imprimer le certificat**. Blobs gardés dans `~/.cache/supply-chain-poc/15/kr` (hors git). Aucune vérification cryptographique : `cosign verify` joindrait d'autres hôtes (racine de confiance de Sigstore) et demanderait son propre accord.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| M1 | Les 2 referrers sont des objets Sigstore (signature ou bundle cosign) ou des attestations (SBOM, provenance), pas d'autres artefacts | moyenne |
| M2 | Au moins un porte un certificat dont l'identité est un workflow GitHub Actions du dépôt `rook/rook` (signature sans clé) | basse |
| M3 | Le manifeste amd64 n'a aucun referrer | moyenne |
| M4 | Les deux referrers visent l'index (`3956e9b9…`), pas un autre digest | haute |

**M1 et M2 comptent le plus** : si une signature sans clé de Rook existe, K3 devra la vérifier (`cosign verify`, sous son propre accord) avant de copier l'image dans Zot ; sinon, l'image n'aura que son digest, comme celle de Ceph (aucune signature trouvée à J3), réserve écrite.

## Ce que la lecture ne mesure pas

- La validité des signatures (pas de `cosign verify`).
- L'image de Ceph (aucune signature trouvée à J3).
