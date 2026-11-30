# Question du pod : lecture de l'admission et de Zot (lecture seule)

Le 30/11/2026, de 22:53:04Z à 22:57:16Z, avant toute proposition. C'est l'étape 4 de l'ordre accepté : faire tourner dans le cluster l'image de traefik publiée en B37, par Zot et par digest. Rien n'a été écrit, ni dans le cluster ni dans Zot. Aucun dry-run serveur n'a été fait.

## Ce que le cluster exige d'un pod

**Politiques générales, en service** (lues avec `kubectl get validatingpolicy`). Elles s'appliquent à tout espace hors des espaces système :
- `images-zot-par-digest` : chaque image vient de `sc-stockage.poc.test:5000/…` et est désignée par `@sha256:` ;
- `limites-obligatoires` : limites de mémoire et de CPU sur chaque conteneur ;
- `jeton-compte-default` : le compte `default` ne monte pas de jeton ;
- `pods-isolation` : ni `hostNetwork`, `hostPID`, `hostIPC` ou `hostPath`, ni conteneur privilégié, et aucune capacité ajoutée sauf `NET_BIND_SERVICE` ;
- `espace-default-interdit`, `zone-build` et `zone-confiance` ne concernent que leurs espaces.

**L'espace `livraison`** :
- il est en Pod Security `restricted` et ne contient rien : aucun pod n'y a jamais tourné, la recette de la brique 08 n'a fait que des dry-run serveur ;
- aucune politique réseau Cilium ne le sélectionne ;
- il est le seul espace couvert par l'`ImageValidatingPolicy` `horodatage-livraison`, prête. Son contenu en service :
  - toutes les images (`glob: "*"`) ;
  - une provenance `https://slsa.dev/provenance/v1` signée par l'attestor `chains`, lue dans `sc-stockage.poc.test:5000/horodatage/bundles`, sans journal de transparence, avec la chaîne de la TSA du PoC ;
  - `required`, `verifyDigest` et `mutateDigest` à vrai ;
  - la clé de l'attestor est celle de Chains : l'empreinte DER de la clé en service et celle de `chains-cle-publique.pem` sont égales (`4fee9da4cb9ab247`).

**Nœuds :**

| Nœud | Zone | Taint | Allouable |
|---|---|---|---|
| sc-build | build | `zone=build:NoSchedule` | 6 CPU, 9,7 Gio |
| sc-confiance | confiance | aucun | 4 CPU, 11,7 Gio |
| sc-stockage | stockage | aucun | 2 CPU, 5,8 Gio |

Hors des espaces de zone, rien n'impose de placement : sans `nodeSelector`, un pod irait sur sc-confiance (qui porte OpenBao) ou sur sc-stockage.

## Ce que la publication de B37 ne fournit pas

- **La clé n'est pas celle qu'exige `livraison`.** La provenance de B37 est signée par `supply-chain-attestation-1`, une clé Ed25519 (empreinte DER `df405ab53b69bdf3`). Celle de Chains est une clé ECDSA P-256 (`4fee9da4cb9ab247`).
- **Le sujet n'est pas un digest de manifeste.** Le sujet image de la provenance est le sha256 du fichier `traefik.tar.gz` (`80c161aeeef30ad6…`). Le cluster tirerait l'image par le digest de son manifeste, qui est autre chose.
- **Pas de jeton RFC 3161.** La provenance n'est pas horodatée.
- **Pas de bundle.** `livraison` lit des bundles Sigstore v0.3. Pour l'image d'essai `f5e6bcb0…`, ils sont rangés en referrers dans `horodatage/bundles` (manifeste OCI, `artifactType` `application/vnd.dev.sigstore.bundle.v0.3+json`, étiquettes `<digest>-<empreinte de signature>`, 110 étiquettes au total).

## Le digest de l'image, mesuré

- **L'archive de `dockerTools.buildLayeredImage` est au format Docker :** un `manifest.json`, 6 couches `layer.tar` non compressées, 189 340 470 octets non compressés, `User` `65532:65532`, `Entrypoint` vers `bin/traefik`.
- **`crane` 0.20.6 ne lit pas l'archive compressée** (`archive/tar: invalid tar header`).
- **Une fois décompressée,** `crane digest --tarball` donne deux fois `sha256:830956e30eee159e9744f02df8e1a33d88ea4a33265abc0e30ba4ec9020af3ad`.
- **Ce digest dépend de l'outil qui pousse,** puisque les couches sont recompressées à la poussée. Il n'est dans aucune provenance.
- **Zot accepte les manifestes Docker :** `http.compat` vaut `["docker2s2"]`.
- **La configuration de Zot en service est celle du dépôt :** `/etc/zot/config.json` et `stockage/zot.json` ont le même sha256 (`eb3496c7…`).

## Effets d'un dépôt neuf dans Zot

- **Droits d'écriture :**
  - hors des motifs nommés (`**`), seul `poc-ecriture`, le compte de l'hôte, peut écrire ;
  - `horodatage/**` : `poc-ecriture` et `poc-horodatage` ;
  - aucun compte ne peut supprimer ;
  - la rétention ne supprime ni les referrers ni les manifestes sans étiquette, sauf pour `vulndb/grype` et `builds/scan/**`.
- **Les lecteurs automatiques ne parcourent que `builds/` :**
  - le CronJob `horodatage/horodatage` (chaque minute, `PREFIXES=builds`) prendrait une étiquette `.att` signée par une autre clé que celle de Chains comme une enveloppe REFUSÉE, comptée en anomalie ;
  - `releve-zot.sh` et `recalcul.py` (KPI de la 20) ne relèvent que `builds/`, et listent le reste comme `HORS` ;
  - les CronJobs de scan visent des images nommées de sample-app.
- **Un dépôt hors de `builds/`** (par exemple `nix/traefik`) n'est donc lu par aucun de ces automates.

## Constat en passant (autre brique, non touché)

Dans `kyverno-permanent.sh`, la recette désigne `builds/essai-signature@sha256:f5e6bcb0…`. Ce manifeste n'est plus dans `builds/essai-signature` (404). Il est dans `builds/sample-app` (200, manifeste OCI). La recette de la brique 08 n'a pas été rejouée ici.

## Les choix

| Choix | Admission | Ce qu'il faut faire | Prix |
|---|---|---|---|
| **A. Espace neuf, hors de `livraison`** | Politiques générales seulement : Zot par digest, limites, jeton, PSS `restricted` | Image dans un dépôt hors de `builds/`, poussée par `poc-ecriture`. Nouvel espace. Pod avec `nodeSelector`, limites, `automountServiceAccountToken: false`, ports au-dessus de 1024 | Aucune vérification de signature à l'admission : la provenance est vérifiée sur l'hôte. Écritures définitives dans Zot, et création d'un espace, hors de « cluster pour signer » |
| **B. `livraison`, avec un second attestor pour la clé Nix** | C9 avec la clé Nix | A, plus : jeton de la TSA sur notre signature, bundle v0.3 dans `horodatage/bundles`, attestor ajouté à `horodatage-livraison` | Modifie l'admission posée par la brique 08. Kyverno avec une clé Ed25519 n'est pas mesuré |
| **C. `livraison`, telle quelle** | C9 avec la clé de Chains | Construction par Tekton, signée par Chains | Ce n'est plus l'image compilée par Nix : hors du périmètre |

**Dans les trois cas,** il faut un nouvel énoncé qui lie le digest du manifeste à la sortie Nix. L'énoncé de B37 nomme le tar.gz. Le plus sûr est de produire le manifeste OCI dans une dérivation Nix : son digest devient alors une sortie de la construction, et non le fruit de l'outil de poussée.
