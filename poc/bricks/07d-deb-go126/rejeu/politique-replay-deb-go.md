# Politique du replay indépendant du deb en Go amont (brique 07d, étape 9)

C'est la politique que le domaine de replay applique au paquet Debian de sample-app compilé par Go amont (brique 07d) : Go de go.dev ajouté à la racine de sbuild de l'image de builder, au lieu du paquet golang de Debian. La VSA du deb la cite dans `policy.uri`, avec son digest : le sha256 de ce fichier au commit qui la fige, avant la signature. `policy.uri` est l'URL GitHub du fichier à ce commit, comme pour la [politique de la brique 10](../../10-independent-replay/politique-replay.md).

Elle reprend la politique du deb de la brique 06 (`06-deb-sbuild/rejeu/politique-replay-deb.md`, version du 16/11/2026, commit `2d366066`), qui reprend celle de la brique 10 en ne changeant que ce qui tient à l'artefact (un paquet Debian construit par sbuild, au lieu d'une image construite par BuildKit). Ici, seul change ce qui tient à Go amont : la racine de sbuild (section 3), les outils du domaine, le code (section 4 bis) et les limites. Le domaine est le même : la VM `sc-replay`, administrée par le propriétaire (D1 b) et hébergée sur le même hyperviseur que le plan de confiance (D2 a). L'indépendance est donc technique, pas organisationnelle.

## 1. Provenance acceptée

Chaque condition est éliminatoire : un échec arrête le replay avant tout build.

1. La provenance est tirée d'un **bundle horodaté** de `horodatage/bundles` (brique 08), copié par l'hôte en lecture anonyme. Dans la VM, chaque bundle est vérifié hors réseau, comme dans la brique 10 :
   - signature avec la clé publique de Chains, prise hors bande dans ce dépôt ;
   - sujet égal au layout du deb ;
   - jeton RFC 3161 de la TSA.

   L'énoncé retenu est celui du bundle vérifié de l'`invocationId` demandé, jamais celui du transport. Le propriétaire désigne cet `invocationId` avant chaque replay, selon un critère fixe : celui de la provenance de PipelineRun la plus récente du sujet (`finishedOn` le plus tardif), celle que juge la porte. Le domaine ne vérifie pas ce critère : il vérifie que l'énoncé retenu est celui de l'`invocationId` demandé. La VSA nomme cette provenance par le bundle qu'elle cite dans `inputAttestations`.
2. `_type`, `predicateType`, `builder.id` et `buildType` : mêmes valeurs que dans la brique 10.
3. Le sujet est le layout OCI du deb (`builds/sample-app-deb`). Son digest est celui comparé à la section 4.
4. `resolvedDependencies` déclare, chacun avec un digest :
   - le commit (`git+https://…/workspace/sample-app.git`, `sha1`) ;
   - la fermeture deb (`builds/fermetures/sample-app-deb`) et la fermeture applicative (`builds/fermetures/sample-app-sources`) ;
   - l'artefact de packaging (`entrees/sample-app/packaging-deb`), qui porte `debian/` et le verrou ;
   - l'image de build (`builds/builders/sbuild-debian13`) et l'image `plateforme/outils-prefetch` ;
   - les bundles des tâches `preparer-deb` et `construire-deb`.

## 2. Entrées et recette

- **Commit** : lu dans un bundle git de Forgejo. Le commit déclaré doit y être présent, et l'arbre de travail est extrait à ce commit, propre.
- **Artefacts** : tirés par digest dans Zot. Leur digest est recalculé dans la VM.
- **Recette** : elle est lue dans les bundles `preparer-deb` et `construire-deb`, par leurs digests déclarés. Quinze lignes clés doivent y figurer telles quelles, sinon le replay est refusé (`rejeu/verifier_deb.py`) :
  - pour la préparation : `git archive` du commit, les trois `oras pull`, l'environnement de Go hors ligne, `go mod vendor` et `go mod verify`, le contrôle d'integrity de marked et son extraction, la copie de `debian/` et le mode de `debian/rules` ;
  - pour la construction : l'archive amont, `dpkg-source -b`, **la commande sbuild**, l'archive de la couche et la configuration du layout.

  La préparation et la construction sont refaites d'après ces lignes (`rejeu/rebuild_deb.sh`). Les écarts voulus sont listés à la section 3 ; toute autre différence avec la recette signée est consignée comme un constat.
- **Fermeture deb** : confrontée au verrou de l'artefact de packaging : même sha256, même taille et même chemin pour chaque paquet, et aucun autre fichier.
- **Image de build déclarée** : seul son manifeste est transporté. Il sert à comparer la couche du chroot (section 3). Son contenu n'est ni exécuté ni réutilisé.
- **Image `outils-prefetch`** : elle sert seulement à lire la version de Go.

## 3. Indépendance du build

- **Chroot reconstruit dans le domaine** (décision du propriétaire du 12/11/2026, point 3 et décision 2) :
  - mmdebstrap dans la VM, depuis l'instantané Debian lu par la VM, avec les options de la tâche `construire-builder` de la plateforme ;
  - apt y vérifie l'InRelease de l'instantané avec `sqv` et le trousseau Debian de la VM, désigné par `signed-by`. Un témoin négatif, avec un trousseau sans les clés de trixie, doit être refusé sur la signature ;
  - **Go amont ajouté à ce chroot dans le domaine**, avec les commandes de la tâche `construire-builder` de la brique 07d (extraction de l'archive sous `usr/local`, puis `tar -r` avec propriétaire 0, tri par nom et date 0), dans un espace de noms sans privilège. L'archive est transportée par l'hôte, sans confiance. Dans la VM :
    - son sha256 doit être celui que publie go.dev pour cette version, inscrit dans le code versionné (`rejeu-go-4.sh`) ;
    - sa signature `.asc` doit être acceptée par `sqv` avec la clé publique Linux de Google, et l'empreinte retournée doit être celle de cette clé ou de sa sous-clé signataire, inscrites elles aussi dans le code versionné. Le fichier de clé arrive par le transport : c'est l'empreinte versionnée qui décide ;
  - **ce qui lie la racine à la construction rejouée, c'est l'égalité de sa couche avec celle de l'image de build déclarée** : le chroot avec Go amont, rangé comme dans l'image de build (commande tar de `construire-builder`), doit donner la couche du chroot de l'image que nomme la provenance vérifiée. Sinon, le replay est refusé.
- **Outils du domaine** :
  - mmdebstrap, sbuild, libsbuild-perl et uidmap, par apt, sans recommandés. Ces quatre paquets sont épinglés aux versions de l'image de build de la plateforme, et leur sha256 est comparé à `builder/paquets.txt` avant l'installation. Leurs dépendances suivent les candidats de trixie, et leurs versions sont comparées à la même liste après l'installation ;
  - Go de go.dev, de la même version que celle d'`outils-prefetch`, installé à part (`/opt`) : la toolchain de `/usr/local/go` sert au replay de l'image de la brique 10 et peut être d'une autre version. Ce Go ne sert qu'à `go mod vendor` ; celui qui compile est celui de la racine.
- **Écarts voulus avec la plateforme**, consignés et non comparés :
  - aucun pod ;
  - le chroot sous `/home/replay/s6b`, et non `/opt/sbuild` ;
  - l'archive de Go amont lue depuis le transport, et non tirée de Zot par la tâche `preparer-builder` ;
  - l'arbre de travail sous `/var/tmp/s6b-r4`, que sbuild en mode unshare doit pouvoir traverser avec un subuid.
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

- Le code qui vérifie, reconstruit et décide de la VSA est versionné dans ce dépôt, dans la brique 07d : `rejeu/verifier_deb.py`, `rejeu/rebuild_deb.sh` et `rejeu/vsa_deb.py` (copies de la brique 06 qui ne diffèrent que par le chemin de Go et celui du chroot), et `rejeu-go-4.sh` pour la racine. L'hôte le copie dans la VM.
- Ce code n'est pas vérifié par le domaine lui-même. Son sha256 est journalisé à chaque passage et **inscrit dans la VSA** (`verifier.version`), avec les versions de sbuild, de mmdebstrap, de dpkg-dev et de Go.

## 5. Niveaux revendiqués (`verifiedLevels`)

- `POC_REPLAY_BIT_IDENTIQUE` si le verdict est `PASSED`. C'est une valeur propre au PoC, sans le préfixe `SLSA_` réservé.
- `SLSA_BUILD_LEVEL_3` n'est pas revendiqué pour le deb (décision du propriétaire du 12/11/2026) : aucune mesure archivée ne le porte pour un build dans un pod Kata privilégié.

Avec un verdict `FAILED`, aucune VSA n'est signée ni poussée.

## 6. Signature et rangement de la VSA

- `verifier.id`, clé et signature : comme dans la brique 10. Clé cosign du domaine, signature dans la VM sans registre ni réseau (`unshare -rn`), `cosign attest-blob --statement` avec une configuration sans service.
- **Rangement** : en referrer OCI 1.1 du layout du deb, dans le dépôt séparé `builds/vsa/sample-app-deb`. Ce dépôt n'est pas un choix : la porte de la brique 08 (`politique/porte/vsa.sh`) dérive le dépôt de la VSA du nom de l'artefact, de `builds/<nom>` vers `builds/vsa/<nom>`. Elle ne retient qu'un énoncé vérifié par la clé du domaine, avec le digest jugé en sujet, le `verifier.id` attendu et `PASSED`.
- Chaque push est soumis à l'accord du propriétaire. Pour le deb en Go amont, il vient après la signature de la VSA, à l'étape 9 de la brique 07d.

## Limites

- Les mêmes que la brique 10 : avec D1 (b) et D2 (a), le propriétaire, ou le root de l'hôte, peut forger à la fois la provenance et la VSA.
- La provenance propre des deux fermetures et de l'artefact de packaging n'est pas vérifiée par le domaine. Seuls leurs digests déclarés le sont.
- Le chroot repose sur les clés de l'archive Debian du trousseau de la VM, et sur l'instantané de snapshot.debian.org.
- Go amont repose sur go.dev et sur la clé de signature Linux de Google : la provenance du deb ne nomme pas l'archive de Go. Elle nomme l'image de builder, dont la provenance (non vérifiée par le domaine) nomme l'archive. Seule l'égalité de la couche du chroot lie Go amont à la construction rejouée.
- La racine sans Go est celle que le domaine a construite le 12/11/2026 (étape `chroot` de la brique 06), revérifiée par son sha256 avant chaque replay ; elle n'est pas reconstruite à chaque fois.
- Une remise à zéro de Zot, comme S5b le 13/11/2026, efface le bundle horodaté que désigne `inputAttestations`, et la VSA avec lui. La VSA ne revient alors que par un bundle versionné re-poussé, si le build reproduit le même digest ; sinon, il faut un nouveau replay.

## Versions

- 12/11/2026, commit `97ae561` : première version, appliquée au deb `039949f9` avec la provenance `454728c5`.
- 16/11/2026 : révision 1.0.0-2 du deb. La section 1 énonce le critère de la provenance sans nommer d'`invocationId`, et la dernière limite ne nomme plus de digest. Les autres sections sont inchangées.
- 30/11/2026 (brique 07d) : deb 1.0.0-4 en Go amont. Section 3 : Go amont ajouté au chroot dans le domaine, sha256 et signature vérifiés ; outils du domaine : Go d'`outils-prefetch` à part ; section 4 bis et limites complétées ; section 6 : la phrase sur l'ordre du push, qui nommait S5b. Les sections 1, 2, 4 et 5 sont inchangées.
