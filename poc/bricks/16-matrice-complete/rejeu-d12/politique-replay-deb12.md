# Politique du replay indépendant du deb bookworm (brique 16, Debian 12, RV)

C'est la politique que le domaine de replay applique au paquet Debian de sample-app construit pour bookworm (brique 16, cible Debian 12) : chroot bookworm, Go de go.dev ajouté à ce chroot. La VSA du deb la cite dans `policy.uri`, avec son digest : le sha256 de ce fichier au commit qui la fige, avant la signature. `policy.uri` est l'URL GitHub du fichier à ce commit, qui doit être poussé.

Elle reprend la politique du deb en Go amont de la brique 07d (`07d-deb-go126/rejeu/politique-replay-deb-go.md`, figée au commit `9d98a475`). Ne change que ce qui tient à bookworm : les noms de l'artefact, de la fermeture et de l'image de build (sections 1, 3 et 6), le chroot (section 3), la description du code du domaine (section 4 bis) et deux limites.

## 1. Provenance acceptée

Chaque condition est éliminatoire : un échec arrête le replay avant tout build.

1. La provenance est tirée d'un **bundle horodaté** de `horodatage/bundles` (brique 08), copié par l'hôte en lecture anonyme. Dans la VM, chaque bundle est vérifié hors réseau, comme dans la brique 10 :
   - signature avec la clé publique de Chains, prise hors bande dans ce dépôt ;
   - sujet égal au layout du deb ;
   - jeton RFC 3161 de la TSA.

   L'énoncé retenu est celui du bundle vérifié de l'`invocationId` demandé, jamais celui du transport. Le propriétaire désigne cet `invocationId` avant chaque replay, selon un critère fixe : celui de la provenance de PipelineRun la plus récente du sujet (`finishedOn` le plus tardif), celle que juge la porte. Le domaine ne vérifie pas ce critère : il vérifie que l'énoncé retenu est celui de l'`invocationId` demandé.
2. `_type`, `predicateType`, `builder.id` et `buildType` : mêmes valeurs que dans la brique 10.
3. Le sujet est le layout OCI du deb (`builds/sample-app-deb12`). Son digest est celui comparé à la section 4.
4. `resolvedDependencies` déclare, chacun avec un digest :
   - le commit (`git+https://…/workspace/sample-app.git`, `sha1`) ;
   - la fermeture deb (`builds/fermetures/sample-app-deb12`) et la fermeture applicative (`builds/fermetures/sample-app-sources`) ;
   - l'artefact de packaging (`entrees/sample-app/packaging-deb`), qui porte `debian/` et le verrou ;
   - l'image de build (`builds/builders/sbuild-debian12`) et l'image `plateforme/outils-prefetch` ;
   - les bundles des tâches `preparer-deb` et `construire-deb`.

## 2. Entrées et recette

- **Commit** : lu dans un bundle git de Forgejo. Le commit déclaré doit y être présent, et l'arbre de travail est extrait à ce commit, propre.
- **Artefacts** : tirés par digest dans Zot. Leur digest est recalculé dans la VM.
- **Recette** : elle est lue dans les bundles `preparer-deb` et `construire-deb`, par leurs digests déclarés. Quinze lignes clés doivent y figurer telles quelles, sinon le replay est refusé (`rejeu-d12/verifier_deb.py`) :
  - pour la préparation : `git archive` du commit, les trois `oras pull`, l'environnement de Go hors ligne, `go mod vendor` et `go mod verify`, le contrôle d'integrity de marked et son extraction, la copie de `debian/` et le mode de `debian/rules` ;
  - pour la construction : l'archive amont, `dpkg-source -b`, **la commande sbuild** (chroot `bookworm-amd64.tar`, `--dist=bookworm`), l'archive de la couche et la configuration du layout.

  La préparation et la construction sont refaites d'après ces lignes (`rejeu-d12/rebuild_deb.sh`). Les écarts voulus sont listés à la section 3 ; toute autre différence avec la recette signée est consignée comme un constat.
- **Fermeture deb** : confrontée au verrou de l'artefact de packaging : même sha256, même taille et même chemin pour chaque paquet, et aucun autre fichier.
- **Image de build déclarée** : seul son manifeste est transporté. Il sert à comparer la couche du chroot (section 3). Son contenu n'est ni exécuté ni réutilisé.
- **Image `outils-prefetch`** : elle sert seulement à lire la version de Go.

## 3. Indépendance du build

- **Chroot bookworm reconstruit dans le domaine** (voie A de la décision 2 du 12/11/2026, appliquée par précédent) :
  - mmdebstrap dans la VM, variante `buildd`, depuis les deux instantanés que nomme la pipeline signée du constructeur (`bookworm` et `bookworm-security`), avec les options et les crochets de la tâche `construire-builder` bookworm ;
  - apt y vérifie les `InRelease` des instantanés avec `sqv` et le trousseau Debian de la VM, désigné par `signed-by`. Un témoin négatif, avec le trousseau des clés retirées de la VM, doit être refusé sur la signature ;
  - les `.deb` du cache doivent figurer dans la liste du chroot de la plateforme (`debian12/chroot-bookworm.txt`), et les paquets installés lui être égaux ;
  - **Go amont ajouté à ce chroot dans le domaine**, avec les commandes de la tâche `construire-builder` (extraction de l'archive sous `usr/local`, puis `tar -r` avec propriétaire 0, tri par nom et date 0), dans un espace de noms sans privilège. L'archive est transportée par l'hôte, sans confiance. Dans la VM :
    - son sha256 doit être celui que publie go.dev pour cette version, inscrit dans le code versionné ;
    - sa signature `.asc` doit être acceptée par `sqv` avec la clé publique Linux de Google, et l'empreinte retournée doit être celle de cette clé ou de sa sous-clé signataire, inscrites elles aussi dans le code versionné. Le fichier de clé arrive par le transport : c'est l'empreinte versionnée qui décide ;
  - **ce qui lie la racine à la construction rejouée, c'est l'égalité de sa couche avec celle de l'image de build déclarée** : le chroot avec Go amont, rangé comme dans l'image de build, doit donner la couche du chroot de l'image que nomme la provenance vérifiée. Sinon, le replay est refusé.
- **Outils du domaine** :
  - mmdebstrap, sbuild, libsbuild-perl et uidmap de la VM (trixie), installés le 12/11/2026 pour la brique 06 et relevés une fois, à l'envoi 1 de RV (`resultats/d12-rv-releve.log`). Les versions de sbuild, de mmdebstrap et de dpkg-dev sont relues par `vsa_deb.py` et inscrites dans la VSA (section 4 bis) ;
  - Go de go.dev, de la même version que celle d'`outils-prefetch`, installé à part (`/opt`). Ce Go ne sert qu'à `go mod vendor` ; celui qui compile est celui du chroot.
- **Écarts voulus avec la plateforme**, consignés et non comparés :
  - aucun pod ;
  - le chroot sous `/home/replay/d12rv`, et non `/opt/sbuild` ;
  - les instantanés lus en http par la VM, au lieu d'un miroir `file://` monté par la tâche ;
  - l'archive de Go amont lue depuis le transport, et non tirée de Zot par la tâche `preparer-builder` ;
  - l'arbre de travail sous `/var/tmp/d12rv-r4`, que sbuild en mode unshare doit pouvoir traverser avec un subuid.
- **Caches froids** : l'arbre de travail est vidé en root à chaque transport, et le reconstructeur refuse de démarrer s'il existe encore.
- **Sans réseau pendant le build** (D4) :
  - le lien de la VM est coupé ;
  - le reconstructeur refuse de démarrer si une interface a encore sa porteuse ;
  - la VSA exige la porteuse à 0 au départ et à la fin de la reconstruction : un résultat obtenu lien établi ne produit jamais de VSA ;
  - les compteurs de l'interface sont relus depuis l'hôte, après la coupure et avant le rétablissement ;
  - le build doit finir avant le rétablissement.
- **Délai** : `timeVerified` est au moins 24 h après `runDetails.metadata.finishedOn` de la provenance.

## 4. Verdict

- **`PASSED`** si toutes les conditions des sections 1 à 3 tiennent, et si **le digest du manifeste reconstruit est égal au digest du sujet**.
- **`FAILED`** sinon. Aucune VSA n'est alors signée.

## 4 bis. Code du domaine

- Le code qui vérifie, reconstruit et décide de la VSA est versionné dans ce dépôt, dans la brique 16 :
  - `rejeu-d12/verifier_deb.py`, `rejeu-d12/rebuild_deb.sh` et `rejeu-d12/vsa_deb.py`, copies de ceux de la brique 07d, produites par `d12-rv-copie.py` ;
  - pour le chroot et la racine, `d12-rv-chroot-vm.sh` et `d12-rv-racine-vm.sh` ;
  - le pilote sur l'hôte, `rejeu-d12.sh`.
  L'hôte copie dans la VM ce qui y tourne.
- Ce code n'est pas vérifié par le domaine lui-même.
  - Les sha256 de `verifier_deb.py`, `rebuild_deb.sh` et `vsa_deb.py` sont **inscrits dans la VSA** (`verifier.version`), avec les versions de sbuild, de mmdebstrap, de dpkg-dev et de Go.
  - Le sha256 du pilote `rejeu-d12.sh` est journalisé en tête de chaque journal d'étape, avec le commit (HEAD), mais **n'est pas inscrit dans la VSA**. Pour le chroot et la racine, l'en-tête des journaux porte le sha256 de leur pilote `d12-rv-envoi2.sh` et le commit ; celui de `d12-rv-chroot-vm.sh` et de `d12-rv-racine-vm.sh` n'est pas journalisé à part. Leur version est déduite, et non mesurée : la règle du projet veut qu'un script soit commité avant d'être lancé, et ces deux fichiers sont identiques entre les commits des en-têtes et celui qui fige cette politique. La politique de la 07d le promettait pour `rejeu-go-4.sh` sans que la VSA l'y mette : c'est l'écart 4 bis de la 07d, que cette politique ne reprend pas.

## 5. Niveaux revendiqués (`verifiedLevels`)

- `POC_REPLAY_BIT_IDENTIQUE` si le verdict est `PASSED`. C'est une valeur propre au PoC, sans le préfixe `SLSA_` réservé.
- `SLSA_BUILD_LEVEL_3` n'est pas revendiqué pour le deb (décision du propriétaire du 12/11/2026) : aucune mesure archivée ne le porte pour un build dans un pod Kata privilégié.

Avec un verdict `FAILED`, aucune VSA n'est signée ni poussée.

## 6. Signature et rangement de la VSA

- `verifier.id`, clé et signature : comme dans la brique 10. Clé cosign du domaine, signature dans la VM sans registre ni réseau (`unshare -rn`), `cosign attest-blob --statement` avec une configuration sans service.
- **Rangement** : en referrer OCI 1.1 du layout du deb, dans le dépôt séparé `builds/vsa/sample-app-deb12`. Ce dépôt n'est pas un choix : la porte de la brique 08 (`politique/porte/vsa.sh`) dérive le dépôt de la VSA du nom de l'artefact, de `builds/<nom>` vers `builds/vsa/<nom>`. Elle ne retient qu'un énoncé vérifié par la clé du domaine, avec le digest jugé en sujet, le `verifier.id` attendu et `PASSED`.
- Chaque push est soumis à l'accord du propriétaire. Pour le deb bookworm, il vient après la signature de la VSA, à l'envoi 6 de RV.

## Limites

- Les mêmes que la brique 10 : avec D1 (b) et D2 (a), le propriétaire, ou le root de l'hôte, peut forger à la fois la provenance et la VSA.
- La provenance propre des deux fermetures et de l'artefact de packaging n'est pas vérifiée par le domaine. Seuls leurs digests déclarés le sont.
- Le chroot repose sur les clés de l'archive Debian du trousseau de la VM, et sur les instantanés de snapshot.debian.org.
- Go amont repose sur go.dev et sur la clé de signature Linux de Google : la provenance du deb ne nomme pas l'archive de Go. Elle nomme l'image de build, dont la provenance (non vérifiée par le domaine) nomme l'archive. Seule l'égalité de la couche du chroot lie Go amont à la construction rejouée.
- Le chroot sans Go a été reconstruit dans le domaine le 10/12/2026 (RV, envoi 2), égal au chroot de la plateforme. Il est revérifié par son sha256 avant chaque replay, mais n'est pas reconstruit à chaque fois.
- Une remise à zéro de Zot efface le bundle horodaté que désigne `inputAttestations`, et la VSA avec lui. La VSA ne revient alors que par un bundle versionné re-poussé, si le build reproduit le même digest ; sinon, il faut un nouveau replay.

## Versions

- 10/12/2026 (brique 16, RV de Debian 12) : première version, pour le deb bookworm `ca044da7`. Elle reprend la politique du deb de la brique 07d (`07d-deb-go126/rejeu/politique-replay-deb-go.md`) ; changent le chroot bookworm reconstruit dans le domaine (section 3), les outils du domaine, le code (section 4 bis) et les limites.
