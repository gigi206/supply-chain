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

## Résultats (« Lis les referrers », 2026-12-04T19:45:13Z ; passage de 19:46:11Z à 19:46:19Z ; étape `manifestes` repassée de 19:46:37Z à 19:46:39Z)

Journaux : [`liste`](kr-liste.log), [`manifestes`](kr-manifestes.log) (premier passage gardé : [`kr-manifestes-passage1.log`](kr-manifestes-passage1.log)), [`contenu`](kr-contenu.log), par [`kr-referrers.sh`](../kr-referrers.sh), commité avant le passage (`0c8fb8a3`). `docker.io` seul, sans identifiants ; aucun certificat imprimé ; pas de `cosign verify`. **Défaut du script au premier passage** : l'étape `manifestes` s'est arrêtée sur une erreur de `jq` (virgule plus liante que le tube) ; expression corrigée et commitée (`5dc281f5`), étape repassée seule. `contenu` lit les fichiers que `manifestes` avait déjà récupérés : il en dépend, mais l'erreur de `jq` n'a touché que l'affichage, pas les fichiers gardés.

| N° | Tenue ? | Mesure |
|---|---|---|
| M1 | **Tenue** | Les 2 referrers de l'index sont des **bundles Sigstore v0.3** (manifeste OCI, configuration vide), contenu DSSE `application/vnd.in-toto+json`, prédicat `https://sigstore.dev/cosign/sign/v1` : des **signatures cosign**, pas des SBOM ni des provenances |
| M2 | **Tenue** | Les 4 certificats ont pour identité (SAN) le workflow `https://github.com/rook/rook/.github/workflows/push-build.yaml@refs/tags/v1.21.3`, émis par l'intermédiaire de Sigstore ; validité de 10 minutes, le 24/11/2026 entre 18:23:30 et 18:34:46 GMT. La ligne de l'émetteur OIDC est **masquée** par le filtre du journal (son nom d'hôte contient le motif « token ») |
| M3 | **Fausse** | Le manifeste amd64 (`bf09f463…`) a lui aussi **2 referrers**, de même forme (bundles Sigstore, signature cosign, même identité) |
| M4 | **Tenue** | Les 2 referrers de l'index ont pour sujet l'index (`3956e9b9…`, type liste Docker), dans le manifeste OCI comme dans l'énoncé in-toto ; ceux du manifeste amd64 visent `bf09f463…` |

**Constats**
- Chaque digest porte **deux** signatures du même workflow, à 4 ou 5 secondes d'écart (certificats de l'index à 18:24:42 et 18:24:46 GMT, du manifeste amd64 à 18:23:30 et 18:23:35 GMT) ; la raison n'est pas lue.
- Chaque bundle contient son certificat, une entrée du journal de transparence et des données d'horodatage : il se vérifie sans étiquette `.sig`, ce qui explique qu'aucune étiquette cosign ne portait ces digests (K1).
- Les blobs relus ont le sha256 annoncé par leur manifeste ; ils sont gardés dans `~/.cache/supply-chain-poc/15/kr` (hors git).
- **Rien n'est vérifié cryptographiquement** : la signature, la chaîne du certificat et l'entrée du journal restent à vérifier (`cosign verify`) avant K3.
