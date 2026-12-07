# Brique 16, Debian 12 : jalon P, prédictions

Préparé le 07/12/2026, à partir de 21:21:31Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et de l'hôte seulement. Aucune requête, ni Zot, ni cluster, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture** : noms jamais acceptés à nommer dans la question, lectures de `preparer-deb` et `construire-deb`, copie non signée de la pipeline, critère de la fermeture écrit d'avance faute de digest de référence.

## Ce que fait P

P prépare les deux entrées que D consommera, dans le [dessin](d12-dessin.md) (jalon P, ligne 111) :

1. **l'artefact de packaging bookworm** : le `debian/` de la 07d (1.0.0-4) avec une entrée de changelog en tête, plus le verrou de L2 ;
2. **la fermeture deb bookworm** : bâtie par une variante de la pipeline `prefetch-deb-sample-app`, comme C6, avec la tâche `prefetch-deb` de T (`16-d12`, deux miroirs).

P ne touche ni `taches.yml`, ni la ConfigMap de la porte, ni les briques closes, ni les étiquettes `07d`, `07d-4`, `s4c` et `16`. La porte ne jugera la fermeture qu'à Q : jusque-là, `prefetch-deb@c97c73d4` n'est pas dans sa liste.

## Fichiers écrits à sec

- **[`debian12/packaging/debian/`](../debian12/packaging/debian/)** : copie de `07d-deb-go126/packaging/debian/`. Seul le changelog diffère, par 8 lignes ajoutées en tête. `dpkg-parsechangelog` de l'hôte, sur ce changelog :
  - `Source` = `sample-app`, `Version` = `1.0.0-4~deb12u1`, `Distribution` = `bookworm` ;
  - `Timestamp` = `1796678785`, `Date` = `Mon, 07 Dec 2026 21:26:25 +0000`. Cette date vient d'un `date -u -R` lancé à 21:26:25Z. Elle deviendra le `SOURCE_DATE_EPOCH` du deb, donc une entrée de son digest.
- **[`debian12/packaging/verrou-deb.txt`](../debian12/packaging/verrou-deb.txt)** : copie de `debian12/verrou-deb.txt` (167 lignes, sha256 `ca4c668d…`, égale par `cmp`). Le fichier écrit par `d12-l2.sh` reste à sa place.
- **[`debian12/pipelines/prefetch-deb-sample-app.yaml`](../debian12/pipelines/prefetch-deb-sample-app.yaml)** : copie non signée, 225 lignes, tirée de la pipeline signée de C3 (`auto-amorcage/pipelines/prefetch-deb-sample-app.signee.yaml`). Le gabarit de la 06 ne sert pas tel quel : `prefetch-deb@c97c73d4` exige `instantane-securite` et `inrelease-securite`. Diff face au fichier de C3 :
  - annotation de signature retirée ;
  - `inrelease` : `0584fba3…` → `77737fa4…` ; l'instantané de `main` reste le 05/11 ;
  - deux paramètres ajoutés : `instantane-securite` (`debian-security/20261207T000000Z`) et `inrelease-securite` (`ae07932d…`) ;
  - `liste` : les 158 lignes de trixie remplacées par les colonnes 4 à 6 du verrou bookworm (167 lignes, dont 19 sous `pool/updates/`) ;
  - bundle de `prefetch` : `0af5fd86` → `c97c73d4` ;
  - `depot` de `publier` : `builds/fermetures/sample-app-deb` → `builds/fermetures/sample-app-deb12`.

  Les quatre valeurs d'instantané et d'InRelease sont égales à celles de `prefetch-chroot` dans `debian12/pipelines/builder-sbuild.yaml`, contrôle par `yq`. Le bundle est égal à la seule ligne `^BUNDLE POUSSÉ prefetch-deb : ` de `d12-t2-bundles-taches.log`. Les deux InRelease égalent ceux du cache `16/d12`, celui de L2.

## Lectures faites avant l'écriture

- **`preparer-deb`** (`06-deb-sbuild/deb/preparer-deb.yaml`, ligne 125) n'exige pour le packaging et la fermeture qu'une référence `sc-stockage.poc.test:5000/*@sha256:*`. Un dépôt ou une étiquette neufs passent ce filtre. Le packaging, la fermeture deb et la fermeture applicative sont fixés dans la pipeline `sample-app-deb` (`sample-app-deb-4.signee.yaml`, lignes 27 à 32) : D en fera une variante.
- **`construire-deb`** (`07d-deb-go126/deb/construire-deb.signee.yaml`) :
  - ligne 54 : `Source`, `Version` et `Timestamp` sont lus par `dpkg-parsechangelog` ;
  - ligne 55 : `amont=${ver%-*}` donne `1.0.0` pour `1.0.0-4~deb12u1` ; l'archive amont reste `sample-app_1.0.0.orig.tar.gz` ;
  - ligne 68 : `--dist=trixie` est passé à sbuild, indépendamment du changelog. D le changera (diff de 2 lignes prévu par T).
- **`debian/rules`** : `VERSION` retire la révision. Le binaire Go portera donc `main.Version=1.0.0`, comme sur trixie.
- **Format source** `3.0 (quilt)` : une révision `-4~deb12u1` y est admise.
- **Lecteurs de `entrees/sample-app/packaging-deb`** : `rejeu-bloc.sh` (lignes 406 à 420) ne lit et ne pousse que l'étiquette `07d-4`, après avoir vérifié son absence. Les autres mentions sont des digests figés de scripts joués (`construction-go*.sh`, bancs de la 08). Une étiquette `16-d12` ne les touche pas. `releve-zot.sh` de la 20 (lignes 31 à 35 et 51 à 54) liste les dépôts hors de `builds/` sans les relever, `entrees/` compris ; il classera `builds/fermetures/sample-app-deb12` en « fermeture ».
- **Droits de Zot** (`08-trust-plane/stockage/zot.json`) :
  - `poc-ecriture` a `create` et `update` sur `**`, donc sur `entrees/` et `tekton/` ;
  - `poc-fermetures` (Secret `zot-fermetures` de `publier-fermeture`) a `create` par digest seulement sur `builds/fermetures/**`, qui couvre `sample-app-deb12`.
- **`publier-fermeture@7fa92ad3`** (lignes 33 à 47 du script signé) : refuse un dépôt hors de `builds/fermetures/`, pousse par digest les fichiers triés (`LC_ALL=C sort`) sauf `bom.json`, avec `org.opencontainers.image.created=1970-01-01T00:00:00Z`.
- **Témoin de forme** : la fermeture trixie `e47f8719` a 163 couches (`fermeture-go-pipeline.log`, lignes 17 et 35), soit 158 paquets + 5 fichiers de `dists/` : InRelease, `Packages.xz`, `Translation-en.xz` et leurs deux copies `by-hash`.
- **Index de bookworm** (InRelease du cache `16/d12`) :

  | Suite | InRelease | `Packages.xz` | `Translation-en.xz` |
  |---|---|---|---|
  | `bookworm` | 151 075 o | `9e0b5aab…`, 8 790 396 o | `a3d4a0bf…`, 6 107 304 o |
  | `bookworm-security` | 34 770 o | `47d7e382…`, 388 024 o | `a15a3de4…`, 243 484 o |

## Étapes du script (écrit après l'accord)

Script prévu : `d12-p.sh`, journal `d12-p-<étape>.log`, refus de tourner si le journal existe, ligne de fin à chaque étape. Il reprend les fonctions de C6 (`c6-fermeture.sh`) et de la 07d (`deb-go.sh`, `fermeture-go.sh`), sans modifier ces fichiers.

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : packaging, témoins, pipeline, calcul de la fermeture, Zot jetable (127.0.0.1, processus local, effacé), PipelineRun rendu sans appel au cluster ; arrêt fermé si un contrôle échoue | aucun (préparation) |
| `signer` | hôte seul : signature de la pipeline par la clé des tâches | **accord** |
| `publier` | vrai Zot (`poc-ecriture`) : packaging et bundle de la pipeline | **accord** |
| `fermeture` | cluster (`builds`), Zot, Grafana : lectures avant, dry-run serveur, un PipelineRun, lectures après | **accord** |

## Prédictions

### `sec` (hôte seul)

- **P-1** Packaging : `debian/` égal à celui de la 07d hors changelog ; changelog = 8 lignes de plus en tête ; verrou = `ca4c668d…` ; `dpkg-parsechangelog` rend les quatre valeurs ci-dessus ; `${ver%-*}` = `1.0.0`. Sept fichiers : six sous `debian/`, plus `verrou-deb.txt`.
- **P-2** Témoin du packaging : le dossier `07d-deb-go126/packaging/`, poussé en deux layouts OCI locaux par la commande de `deb-go-4.sh` (type `application/vnd.supply-chain.packaging-deb.v1`), redonne **`d4b7f14c…`** (`PKGGO`, `deb-go-4.sh`, ligne 49), le packaging en service. Confiance haute.
- **P-3** Packaging bookworm : deux layouts locaux, même digest `D_PKG`, écrit au journal. Valeur non prédite.
- **P-4** Pipeline : diff face au fichier de C3 limité aux lignes listées plus haut ; valeurs égales aux fichiers sources ; épingle de `publier` = `7fa92ad3` (égale à `PF` de `fermeture-go.sh`) ; aucune occurrence de `0af5fd86`, `4dac0609`, `7378260c` ni `0584fba3`.
- **P-5a** Forme du manifeste : le calcul en python décrit en P-5, appliqué à quelques fichiers factices, donne au bit près le blob de manifeste qu'écrit l'oras de l'hôte (`oras push --oci-layout`, mêmes options que `publier-fermeture`) dans un layout local. Confiance haute.
- **P-5** Témoin du calcul de la fermeture : un calcul en python du manifeste qu'écrit `publier-fermeture` (une couche par fichier, titre = chemin, ordre `LC_ALL=C`, configuration vide, type d'artefact et annotation de date), appliqué aux données de trixie (verrou de la 07d, InRelease `0584fba3` en cache, `Packages.xz` et `Translation-en.xz` lus dans cet InRelease), redonne **`e47f8719…`** (`FERMETURE_ATTENDUE`, `rejeu-bloc.sh`, ligne 90). Ce calcul ne lit que des sha256 et des tailles : aucun paquet n'est tiré. Confiance moyenne : l'oras du pod de `publier` (`outils-horodatage@c7bebae2`) n'est pas celui de l'hôte, dont P-5a lit la forme. **Si le témoin échoue, arrêt fermé avant la signature**, car le critère de P-18 repose sur le même modèle. Le script lit alors en anonyme le manifeste de `e47f8719` (lecture comprise dans l'accord) et écrit au journal son diff face au calcul. Décision avec toi.
- **P-6** Fermeture bookworm prédite : le même calcul sur le verrou bookworm et les deux InRelease du cache donne **177 couches** (167 paquets + 2 × 5) et un digest `F_PREDIT`, écrit au journal **avant** tout appel au cluster. Taille totale : **162 214 893 octets**, dont 146 685 685 en blobs distincts (les copies `by-hash` sont dédupliquées). Ce que le témoin trixie n'exerce pas, contrôlé à part : deux suites, et 19 chemins sous `pool/updates/main/`, seul motif de ce genre que la tâche admet. L'ordre du calcul doit être égal à `LC_ALL=C sort` des 177 chemins : en locale C, `bookworm-security/` passe avant `bookworm/`, puisque `-` trie avant `/`.
- **P-7** PipelineRun `p-16-d12-fermeture-1` rendu par `pr_json`, extrait de `fermeture-go.sh` (lignes 207 à 215) comme en C6 : face au rendu de C6, il ne diffère qu'en deux chemins, `metadata.name` et la valeur du paramètre `bundle`.

### `signer` (hôte seul)

- **P-8** `tkn pipeline sign` avec la clé des tâches, une fois ; `tkn pipeline verify` l'accepte avec la clé publique ; le contenu signé, normalisé, est égal à la copie ; une copie altérée (première ligne de liste) est refusée. Fichier versionné `debian12/pipelines/prefetch-deb-sample-app.signee.yaml`.
- **P-9** Bundle prédit : deux poussées du fichier signé dans le Zot jetable donnent le même digest `B_PREDIT`.

### `publier` (vrai Zot, `poc-ecriture`)

- **P-10** Avant : les listes d'étiquettes des deux dépôts sont **lues** et écrites au journal. `16-d12` y est absente. Seules deux valeurs sont prédites : `entrees/sample-app/packaging-deb:07d-4` sert `d4b7f14c` (repoussée par le rejeu du 01/12, `rejeu-bloc.sh`, lignes 406 à 415) et `tekton/pipelines/prefetch-deb-sample-app:16` sert `5cdee245` (C3). Les autres étiquettes ne sont pas prédites : le rejeu de zéro du 01/12 a vidé Zot.
- **P-11** Packaging : deux poussées sous `entrees/sample-app/packaging-deb:16-d12`, même digest, égal à `D_PKG`. Tiré par digest dans un dossier vide, il redonne les sept fichiers, égaux à ceux du dépôt.
- **P-12** Bundle : deux poussées sous `tekton/pipelines/prefetch-deb-sample-app:16-d12`, même digest, égal à `B_PREDIT`.
- **P-13** Après : chaque liste d'étiquettes = celle d'avant, plus `16-d12` ; les étiquettes d'avant servent les mêmes digests.

### `fermeture` (cluster, Zot, Grafana)

**Avant**
- **P-14** Le PipelineRun `p-16-d12-fermeture-1` n'existe pas. Le dépôt `builds/fermetures/sample-app-deb12` n'existe pas (lecture anonyme). Dry-run serveur du PipelineRun : admis.

**PipelineRun**
- **P-15** `p-16-d12-fermeture-1` réussit (`True|Succeeded`) en moins de 5 min. C6 a mis 187 s ; la borne est de 3600 s.
- **P-16** Deux TaskRuns (`prefetch`, `publier`) réussis, pods sur `sc-build`, `runtimeClassName` vide. Le pod de `prefetch` porte `tekton.dev/task=prefetch-deb` ; son image d'étape est la graine `627a3614`. Le pod de `publier` a l'image `outils-horodatage@c7bebae2`.
- **P-17** Journal de `prefetch` : `uid=65532`, `apt 3.0.3`, les quatre lignes d'index (deux par suite, sha256 et tailles du tableau ci-dessus), `miroir : 167 paquets, 130970632 octets`.
- **P-18** Journal de `publier` : `177 couches`. `IMAGE_DIGEST` du PipelineRun = **`F_PREDIT`**. Le manifeste lu en anonyme a 177 couches, égales une à une, en titre, sha256 et taille, à celles du calcul de P-6.
- **P-19** Chains signe le PipelineRun et ses deux TaskRuns.

**Après**
- **P-20** `.att` de `F_PREDIT` : 0 → 2 couches, vérifiées par la clé de Chains, comme en C6 ; une seule porte l'`invocationId` du PipelineRun (son uid, écrit au journal). `.sig` : compte relevé, non prédit.
- **P-21** Provenance de cet `invocationId` :
  - sujet `builds/fermetures/sample-app-deb12@F_PREDIT` ;
  - deux tâches, `prefetch-deb` et `publier-fermeture`, avec `IMAGE_URL` et `IMAGE_DIGEST` ;
  - dépendances citées : le bundle `16-d12` de la pipeline (`B_PREDIT`), `prefetch-deb@c97c73d4`, la graine `627a3614`, `publier-fermeture@7fa92ad3`, `outils-horodatage@c7bebae2`, et **les deux InRelease** `77737fa4` et `ae07932d`, car la tâche publie deux résultats `*_ARTIFACT_INPUTS` ;
  - absents : `0af5fd86`, `4dac0609`, `5cdee245` et `0584fba3`.
  - La graine sera citée **probablement** sous `builds/builders/sbuild-debian13`, et non sous `plateforme/graines/` : c'est la leçon de C6, et le nom n'est pas jugé.
- **P-22** La clé des tâches est refusée sur ces attestations (témoin négatif).
- **P-23** Horodatage : dans les 5 min qui suivent, les referrers de `F_PREDIT` dans `horodatage/bundles` passent de 0 à 2. Le CronJob `horodatage` (`PREFIXES=builds`) couvre le dépôt neuf. Confiance moyenne : c'est son premier dépôt neuf sous `builds/fermetures/` depuis la 07d.
- **P-24** Grafana (compte auditeur), relevé quelques minutes après la fin :
  - Loki : des lignes pour chacun des deux pods (compte seulement) ;
  - audit de Zot citant `sample-app-deb12` : de 0 à plus de 0 ;
  - Prometheus : `disque_utilise_ratio` de sc-stockage en hausse de **moins de 0,005**. Environ 0,0035 si aucun blob n'est déjà présent : 146,7 Mo sur environ 42,06 Go. C'est une **extrapolation** : la taille du disque est déduite des 40 110 Mio de l'agrandissement.
- **P-25** Objets laissés : le PipelineRun, ses deux TaskRuns et son PVC sont **gardés**, comme en C6 et en B ; leur uid est écrit au journal. Rien n'est retiré, ni dans le cluster, ni dans Zot.

### Branches d'échec, écrites d'avance

- **Témoin P-2 ou P-5 en échec** : arrêt fermé dans `sec`, avant toute signature. Décision avec toi.
- **Résolution refusée** (VerificationPolicy ou résolveur) : PipelineRun en échec sans pod de `prefetch`, rien dans Zot. Arrêt ; raison lue dans les conditions du PipelineRun et des TaskRuns, sans les Events.
- **Échec de `prefetch`** (réseau, index ou paquet) : rien n'est publié. Arrêt et décision avec toi.
- **Digest différent de `F_PREDIT`** : écart. La fermeture publiée reste, sans étiquette (aucun compte n'a `delete`). Le relevé des couches face au calcul dira ce qui diffère. Décision avec toi avant D.

## Ce qui reste hors de P

- **Q** : la porte ne connaît pas `prefetch-deb@c97c73d4` tant que `taches.yml` n'est pas posé. La nouvelle fermeture ne serait pas admise aujourd'hui. C'est voulu (une seule pose) et **non mesuré**.
- **Rejeu de zéro** : il ne connaît ni l'étiquette `16-d12`, ni le dépôt `sample-app-deb12`. Un rejeu de zéro les perdrait, comme le constructeur de B.
- **KPI** : le dépôt `sample-app-deb12` est hors des KPI, conformément à B2. Il reste consultable dans Grafana par l'audit de Zot et les journaux des pods.

## Valeurs qui deviennent définitives

Zot n'a pas de droit de suppression. Le lancement fixerait donc trois choix que tu n'as pas encore validés :

- la **version** `1.0.0-4~deb12u1`, entrée dans l'artefact de packaging, que le dessin présentait comme une proposition ;
- le **dépôt de la fermeture** `builds/fermetures/sample-app-deb12`, qui suit B2 (« à confirmer dans les prédictions ») ;
- l'**artefact de packaging** sous le dépôt existant `entrees/sample-app/packaging-deb`, à l'étiquette `16-d12`, sur le précédent des étiquettes poussées par la 06 et la 07d (`s4c`, `07d`, `07d-4` ; présence actuelle non lue, sauf `07d-4`, repoussée par le rejeu). B2 ne tranche pas les entrées.

## Temps

Pour P, je prévois **environ 1 h 30 min** : préparation, script, passage et consignation, sur le modèle de C6 (24 min 36 s pour le passage et sa consignation). C'est une prévision, pas une mesure.

## Question (un seul envoi)

Lancer P en entier : `sec`, puis `signer`, `publier` et `fermeture`. Cela couvre, et rien d'autre :

- **sur l'hôte** : la signature de la pipeline bookworm par la clé des tâches, lue par `tkn`, jamais affichée ;
- **dans le vrai Zot**, compte `poc-ecriture` :
  - deux poussées du packaging sous `entrees/sample-app/packaging-deb:16-d12` ;
  - deux poussées du bundle sous `tekton/pipelines/prefetch-deb-sample-app:16-d12` ;
- **dans l'espace `builds`** :
  - `kubectl create --dry-run=server`, puis `create` du PipelineRun `p-16-d12-fermeture-1` ;
  - ce que Tekton crée pour lui : son PVC, ses deux pods de tâches et, probablement, le pod de l'affinity assistant ;
  - les lectures `get` (PipelineRun, TaskRuns, pods par l'étiquette `tekton.dev/pipelineRun`, PVC par son nom) et `logs` des deux pods de tâches. Ni `get events`, ni **aucun `delete`** ;
- **la sortie** du pod de `prefetch` vers `snapshot.debian.org` en 80, DNS compris, pour `debian` et `debian-security` ;
- **l'écriture** par `publier-fermeture`, par digest, dans le dépôt **neuf** `builds/fermetures/sample-app-deb12` ;
- **les signatures de Chains** et leurs écritures `.att` et `.sig` ;
- **l'horodatage automatique** qui suit : le CronJob `horodatage` en service écrira dans `horodatage/bundles` ;
- **les lectures** anonymes de Zot (listes d'étiquettes, manifestes, dont celui de `e47f8719` si le témoin P-5 échoue), et `cosign verify-attestation` avec la clé de Chains et la clé publique des tâches ;
- **Grafana**, compte auditeur : Loki (comptes seulement) et Prometheus.

Ni ssh, ni VM. Le lancement fixe les trois valeurs ci-dessus. Le script sera écrit après l'accord, commité, relu par le conseiller, recommité, puis lancé ; `sec` passe d'abord, avec arrêt fermé avant toute signature.

## Note de relecture

Le conseiller a relu l'approche avant l'écriture, puis ces prédictions après `275c6f21` : chiffres recalculés justes (`Timestamp`, tailles, 177 couches). Retouches faites ensuite, **non relues** : étiquettes d'avant lues et non supposées (P-10, P-13), classement de `releve-zot.sh` lu (lignes 31 à 35 et 51 à 54), renvoi de P-5 corrigé (P-18), forme du manifeste contrôlée sur l'oras de l'hôte (P-5a), contrôles de ce que le témoin trixie n'exerce pas (deux suites, `pool/updates/main/`, ordre en locale C), lecture du manifeste de `e47f8719` en branche d'échec, ajoutée à la liste de l'accord.
