# Politique du replay indépendant du deb noble (brique 16, Ubuntu 24.04, RV)

**Politique figée le 28/12/2026**, validée par le propriétaire (« 1 », 2026-12-28T22:30:43Z), puis modifiée le même jour sur sa décision : le délai de 24 h est levé pour ce deb (« Fait le tout de suite », 2026-12-28T22:51:27Z ; section 3).

C'est la politique que le domaine de replay applique au paquet Debian de sample-app construit pour Ubuntu 24.04 (noble) : chroot noble, Go et Node amont ajoutés à ce chroot. La VSA du deb la cite dans `policy.uri`, avec son digest : le sha256 de ce fichier au commit qui la fige, avant la signature. `policy.uri` est l'URL GitHub du fichier à ce commit, qui doit être poussé.

Elle reprend la politique du deb bookworm (`rejeu-d12/politique-replay-deb12.md`). Ne change que ce qui tient à noble : les noms de l'artefact, de la fermeture et de l'image de build (sections 1, 3 et 6), le chroot, le trousseau d'Ubuntu et Node (section 3), la description du code du domaine (section 4 bis), le délai (section 3) et les limites.

## 1. Provenance acceptée

Chaque condition est éliminatoire : un échec arrête le replay avant tout build.

1. La provenance est tirée d'un **bundle horodaté** de `horodatage/bundles` (brique 08), copié par l'hôte en lecture anonyme. Dans la VM, chaque bundle est vérifié hors réseau, comme dans la brique 10 :
   - signature avec la clé publique de Chains, prise hors bande dans ce dépôt ;
   - sujet égal au layout du deb ;
   - jeton RFC 3161 de la TSA.

   L'énoncé retenu est celui du bundle vérifié de l'`invocationId` demandé, jamais celui du transport. Le propriétaire désigne cet `invocationId` avant chaque replay, selon un critère fixe : celui de la provenance de PipelineRun la plus récente du sujet (`finishedOn` le plus tardif), celle que juge la porte. Le domaine ne vérifie pas ce critère : il vérifie que l'énoncé retenu est celui de l'`invocationId` demandé.
2. `_type`, `predicateType`, `builder.id` et `buildType` : mêmes valeurs que dans la brique 10.
3. Le sujet est le layout OCI du deb (`builds/sample-app-ubuntu2404`). Son digest est celui comparé à la section 4.
4. `resolvedDependencies` déclare, chacun avec un digest :
   - le commit (`git+https://…/workspace/sample-app.git`, `sha1`) ;
   - la fermeture deb (`builds/fermetures/sample-app-ubuntu2404`) et la fermeture applicative (`builds/fermetures/sample-app-sources`) ;
   - l'artefact de packaging (`entrees/sample-app/packaging-deb`), qui porte `debian/` et le verrou ;
   - l'image de build (`builds/builders/sbuild-ubuntu2404`) et l'image `plateforme/outils-prefetch` ;
   - les bundles des tâches `preparer-deb` et `construire-deb`.

## 2. Entrées et recette

- **Commit** : lu dans un bundle git de Forgejo. Le commit déclaré doit y être présent, et l'arbre de travail est extrait à ce commit, propre.
- **Artefacts** : tirés par digest dans Zot. Leur digest est recalculé dans la VM.
- **Recette** : elle est lue dans les bundles `preparer-deb` et `construire-deb`, par leurs digests déclarés. Quinze lignes clés doivent y figurer telles quelles, sinon le replay est refusé (`rejeu-u24/verifier_deb.py`) :
  - pour la préparation : `git archive` du commit, les trois `oras pull`, l'environnement de Go hors ligne, `go mod vendor` et `go mod verify`, le contrôle d'integrity de marked et son extraction, la copie de `debian/` et le mode de `debian/rules` ;
  - pour la construction : l'archive amont, `dpkg-source -b`, **la commande sbuild** (chroot `noble-amd64.tar`, `--dist=noble`), l'archive de la couche et la configuration du layout.

  La préparation et la construction sont refaites d'après ces lignes (`rejeu-u24/rebuild_deb.sh`). Les écarts voulus sont listés à la section 3 ; toute autre différence avec la recette signée est consignée comme un constat.
- **Fermeture deb** : confrontée au verrou de l'artefact de packaging : même sha256, même taille et même chemin pour chaque paquet, et aucun autre fichier.
- **Image de build déclarée** : seul son manifeste est transporté. Il sert à comparer la couche du chroot (section 3). Son contenu n'est ni exécuté ni réutilisé.
- **Image `outils-prefetch`** : elle sert seulement à lire la version de Go.

## 3. Indépendance du build

- **Chroot noble reconstruit dans le domaine** :
  - mmdebstrap dans la VM, variante `buildd`, depuis l'instantané que nomme la pipeline signée du constructeur (suites `noble` et `noble-security`, composants `main universe`), avec les options et les crochets de la tâche `construire-builder` noble, dont `--skip=output/dev` ;
  - apt y vérifie les `InRelease` avec `sqv` et le trousseau d'Ubuntu. **Ce trousseau n'est pas celui de la VM**, qui est une Debian : il vient du paquet `ubuntu-keyring`, transporté par l'hôte et accepté sur le seul sha256 qu'inscrit la liste versionnée du chroot (`ubuntu2404/chroot-noble.txt`). C'est la même ancre que la plateforme. Un témoin négatif, avec le trousseau Debian de la VM, doit être refusé faute de clé ;
  - les `.deb` du cache doivent figurer dans cette liste, et les paquets installés lui être égaux ;
  - **Go puis Node amont ajoutés à ce chroot dans le domaine**, avec les commandes de la tâche `construire-builder`, dans un espace de noms sans privilège. Les archives sont transportées par l'hôte, sans confiance. Dans la VM :
    - Go : sha256 égal à celui que fixe la pipeline signée ; signature `.asc` acceptée par `sqv`, empreinte de la clé publique Linux de Google ou de sa sous-clé, inscrite dans le code versionné ;
    - Node : fichier de sommes signé accepté par `sqv`, empreinte du signataire inscrite dans le code versionné ; sha256 de l'archive égal à celui de ces sommes et à celui de la pipeline signée ; sha256 de `bin/node` égal à celui de la pipeline signée ;
    - les fichiers de clés arrivent par le transport : ce sont les empreintes versionnées qui décident ;
  - **ce qui lie la racine à la construction rejouée, c'est l'égalité de sa couche avec celle de l'image de build déclarée** : le chroot avec Go et Node amont, rangé comme dans l'image de build, doit donner la couche du chroot de l'image que nomme la provenance vérifiée. Sinon, le replay est refusé.
- **Outils du domaine** :
  - mmdebstrap, sbuild, libsbuild-perl et uidmap de la VM (trixie), installés le 12/11/2026 pour la brique 06 et relevés une fois, en session A de RV (`resultats/u24-rv-releve.log`). Les versions de sbuild, de mmdebstrap et de dpkg-dev sont relues par `vsa_deb.py` et inscrites dans la VSA (section 4 bis) ;
  - Go de go.dev, de la même version que celle d'`outils-prefetch`, installé à part (`/opt`). Ce Go ne sert qu'à `go mod vendor` ; celui qui compile est celui du chroot.
- **Écarts voulus avec la plateforme**, consignés et non comparés :
  - aucun pod ;
  - le chroot sous `/home/replay/u24rv`, et non `/opt/sbuild` ;
  - l'instantané lu en https par la VM, au lieu d'un miroir `file://` monté par la tâche ; le certificat y est validé par le magasin de la VM, et non par le lot que fixe la tâche `preparer-builder` ;
  - les archives de Go et de Node lues depuis le transport, et non tirées de Zot ;
  - l'archive de Node extraite avec `--no-same-owner` : son uid n'existe pas dans l'espace de noms ; le propriétaire est remis à 0 à l'ajout au chroot ;
  - l'arbre de travail sous `/var/tmp/u24rv-r4`, que sbuild en mode unshare doit pouvoir traverser avec un subuid.
- **Caches froids** : l'arbre de travail est vidé en root à chaque transport, et le reconstructeur refuse de démarrer s'il existe encore.
- **Sans réseau pendant le build** (D4) :
  - le lien de la VM est coupé ;
  - le reconstructeur refuse de démarrer si une interface a encore sa porteuse ;
  - la VSA exige la porteuse à 0 au départ et à la fin de la reconstruction : un résultat obtenu lien établi ne produit jamais de VSA ;
  - les compteurs de l'interface sont relus depuis l'hôte, après la coupure et avant le rétablissement ;
  - le build doit finir avant le rétablissement.
- **Délai** : **aucun délai minimal**. `timeVerified` doit être postérieur à `runDetails.metadata.finishedOn` de la provenance. C'est une **dérogation du propriétaire** pour ce deb (« Fait le tout de suite », 2026-12-28T22:51:27Z) : la règle du projet (`docs/01-exigences.md`) et les politiques des autres artefacts gardent au moins 24 h. L'écart réel se lit dans la VSA et la provenance.

## 4. Verdict

- **`PASSED`** si toutes les conditions des sections 1 à 3 tiennent, et si **le digest du manifeste reconstruit est égal au digest du sujet**.
- **`FAILED`** sinon. Aucune VSA n'est alors signée.

## 4 bis. Code du domaine

- Le code qui vérifie, reconstruit et décide de la VSA est versionné dans ce dépôt, dans la brique 16 :
  - `rejeu-u24/verifier_deb.py`, `rejeu-u24/rebuild_deb.sh` et `rejeu-u24/vsa_deb.py`, copies de ceux de Debian 12 (eux-mêmes copiés de la brique 07d), produites par `u24-rv-copie.py` ;
  - pour le chroot et la racine, `u24-rv-racine.sh` sur l'hôte, `u24-rv-chroot-vm.sh` et `u24-rv-racine-vm.sh` dans la VM ;
  - le pilote sur l'hôte, `rejeu-u24.sh`.
  L'hôte copie dans la VM ce qui y tourne.
- Ce code n'est pas vérifié par le domaine lui-même.
  - Les sha256 de `verifier_deb.py`, `rebuild_deb.sh` et `vsa_deb.py` sont **inscrits dans la VSA** (`verifier.version`), avec les versions de sbuild, de mmdebstrap, de dpkg-dev et de Go.
  - Le sha256 du pilote `rejeu-u24.sh` est journalisé en tête de chaque journal d'étape, avec le commit (HEAD), mais **n'est pas inscrit dans la VSA**. Pour le chroot et la racine, l'en-tête des journaux porte le commit, les 16 premiers caractères du sha256 du pilote et ceux du corps exécuté dans la VM.
  - Les versions de Go et de Node du chroot ne sont pas inscrites dans la VSA : le champ `go` y est celui de l'outil qui prépare `vendor/`. L'égalité de la couche du chroot les couvre.

## 5. Niveaux revendiqués (`verifiedLevels`)

- `POC_REPLAY_BIT_IDENTIQUE` si le verdict est `PASSED`. C'est une valeur propre au PoC, sans le préfixe `SLSA_` réservé.
- `SLSA_BUILD_LEVEL_3` n'est pas revendiqué pour le deb (décision du propriétaire du 12/11/2026) : aucune mesure archivée ne le porte pour un build dans un pod Kata privilégié.

Avec un verdict `FAILED`, aucune VSA n'est signée ni poussée.

## 6. Signature et rangement de la VSA

- `verifier.id`, clé et signature : comme dans la brique 10. Clé cosign du domaine, signature dans la VM sans registre ni réseau (`unshare -rn`), `cosign attest-blob --statement` avec une configuration sans service.
- **Rangement** : en referrer OCI 1.1 du layout du deb, dans le dépôt séparé `builds/vsa/sample-app-ubuntu2404`. Ce dépôt n'est pas un choix : la porte de la brique 08 (`politique/porte/vsa.sh`) dérive le dépôt de la VSA du nom de l'artefact, de `builds/<nom>` vers `builds/vsa/<nom>`. Elle ne retient qu'un énoncé vérifié par la clé du domaine, avec le digest jugé en sujet, le `verifier.id` attendu et `PASSED`.
- Chaque push est soumis à l'accord du propriétaire. Pour le deb noble, il vient après la signature de la VSA, en session B de RV.

## Limites

- Les mêmes que la brique 10 : avec D1 (b) et D2 (a), le propriétaire, ou le root de l'hôte, peut forger à la fois la provenance et la VSA.
- La provenance propre des deux fermetures et de l'artefact de packaging n'est pas vérifiée par le domaine. Seuls leurs digests déclarés le sont.
- Le chroot repose sur la clé de l'archive d'Ubuntu, apportée par l'hôte et acceptée sur un sha256 inscrit dans ce dépôt, et sur l'instantané de snapshot.ubuntu.com. Pour Debian, la VM avait son propre trousseau : l'indépendance est ici un peu moindre.
- Go amont repose sur go.dev et la clé de signature Linux de Google, Node amont sur nodejs.org et la clé d'un signataire de ses versions. La provenance du deb ne nomme aucune de ces archives : elle nomme l'image de build, dont la provenance (non vérifiée par le domaine) les nomme. Seule l'égalité de la couche du chroot les lie à la construction rejouée.
- Le chroot est reconstruit une fois dans le domaine (session A de RV). Il est revérifié par son sha256 avant chaque replay, mais n'est pas reconstruit à chaque fois.
- Le délai de 24 h étant levé, ce replay ne dit rien d'un contenu qui dépendrait du jour de construction. L'attestation est, sur ce point, plus faible que celle du deb bookworm.
- Une remise à zéro de Zot efface le bundle horodaté que désigne `inputAttestations`, et la VSA avec lui. La VSA ne revient alors que par un bundle versionné re-poussé, si le build reproduit le même digest ; sinon, il faut un nouveau replay.

## Versions

- 28/12/2026 (brique 16, RV d'Ubuntu 24.04) : première version, pour le deb noble `9a39e898`. Changent, par rapport au deb bookworm : le chroot noble, le trousseau d'Ubuntu, Node amont (section 3), le code (section 4 bis) et les limites.
- 28/12/2026, avant toute signature : délai de 24 h levé (section 3) et limite correspondante (« Fait le tout de suite », 2026-12-28T22:51:27Z). La version précédente est au commit `ef01b233` ; aucune VSA ne la cite.
