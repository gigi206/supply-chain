# Brique 16, Debian 12, jalon B : premier PipelineRun de la pipeline bookworm (prédictions)

Écrit le 07/12/2026, à partir de 19:03:15Z, à sec, après le « Continue » du propriétaire. Ce mot ne vaut que la préparation. Je n'ai lu que le dépôt et l'hôte : aucune requête, ni Zot, ni cluster (aucun `kubectl`, même en lecture), ni VM, ni signature. Le conseiller a relu l'approche avant l'écriture. Il a demandé trois lectures (la 20, les lecteurs du catalogue, le précédent d'un dépôt neuf) et quatre changements de forme par rapport à R ; tout est repris ci-dessous. **Rien n'est lancé.** Le script s'écrira après l'accord. Il sera ensuite commité, relu par le conseiller, recommité, puis lancé.

## Ce que fait B

B lance **une fois**, à la main, la pipeline signée à l'envoi 2 de T : `tekton/pipelines/builder-sbuild@433eeb03…`, étiquette `16-d12`. C'est la première exécution par Tekton de ce qui a été signé.

| Tâche de la pipeline | Bundle | Rôle |
|---|---|---|
| `prefetch` | `prefetch-deb@0af5fd86…` (C2, en service) | miroir trixie de la racine, 199 paquets |
| `prefetch-chroot` | `prefetch-deb@c97c73d4…` (T, `16-d12`) | miroir bookworm et `bookworm-security`, 141 paquets ; après `prefetch` |
| `preparer` | `preparer-builder@b4635986…` (07d) | archive Go amont |
| `construire` | `construire-builder@fda4f065…` (T, `16-d12`) | racine trixie et chroot bookworm, sous Kata |
| `publier` | `publier-image@d21931f3…` (07d) | `builds/builders/sbuild-debian12`, par digest |

Le banc de T a joué les scripts entiers dans des pods nus, et il a obtenu le manifeste `5b257f00…`. B le prédit, mais **le banc ne valait pas B** : Tekton n'avait ni substitué les paramètres neufs, ni monté le workspace `chroot`, ni résolu les bundles. Chains n'avait rien signé.

B ne touche ni `taches.yml`, ni la ConfigMap de la porte, ni `rejeu-bloc.sh`, ni les 06, 07d, 08 et 09. Les PipelineRuns de C6 et de R ne sont pas touchés.

## Lectures faites avant l'écriture

- **Forme du PipelineRun.** Elle reprend `pr_json` de `07d/pipeline-go.sh` (lignes 263 à 272), comme R :
  - espace `builds`, résolveur `bundles`, PVC de **2 Gi**, compte `build`, nœud `zone=build` ;
  - Kata pour la seule tâche `construire` (`taskRunSpecs`) ; ce nom est gardé dans la copie.

  R a extrait `pr_json` et `fin_pr` sans `purger_pr`, qui **supprime** (`08-trust-plane/commun.sh`, lignes 114 à 122) ; B fera de même. Le nom `b-16-d12-builder-1` est neuf.
- **VerificationPolicy** (`08-trust-plane/politique/verification-policy.yaml`) :
  - motif `sc-stockage\.poc\.test:5000/tekton/(tasks|pipelines)/[a-z0-9-]+`, une seule autorité (la clé des tâches), mode `enforce` ;
  - les trois bundles de T relèvent de ce motif. Leurs signatures ont été acceptées par la clé publique à l'envoi 2, mais **aucune résolution n'a eu lieu par le cluster**.
- **Droit d'écrire le dépôt neuf.** `zot.json` (lignes 81 à 118) donne à `poc-images`, sur `builds/**`, `read` et `create` à la condition `req.referenceType != "tag"`. `publier-image` pousse par digest, sans étiquette.
  - **Précédent lu** : au rejeu de zéro du 01/12, après la recréation de Zot par J3, `publier-image` a publié `builds/builders/sbuild-debian13@627a3614` (`07d/resultats/rejeu-bloc-go-amont-3/builder.log`, lignes 45 et 55).
  - Il n'a pas été vérifié que le dépôt était absent juste avant ce passage.
- **Horodatage.** `horodater.sh` (lignes 117 à 127) énumère par `oras repo ls` chaque dépôt sous `$PREFIXES`, `builds` compris, puis chaque étiquette `.att`. Le dépôt neuf sera donc pris **sans réglage**.
- **La 20, effet renvoyé à B par T2.**
  - `recalcul.py` : produits fixés (`PRODUITS`, ligne 41 : `sample-app`, `sample-app-deb`, `sample-app-rpm`) et `N_SUJETS = 4` (ligne 56), comparés ligne 331. Les sujets ne viennent que de `PRODUITS` (lignes 208 à 218, étiquettes de `builds/<produit>`). Le catalogue ne sert qu'à tester la présence des dépôts d'attestations de chaque produit, `builds/scan|vsa|vex/<produit>` (lignes 196, 226 et 227). **Un dépôt `builds/builders/…` neuf ne change aucun KPI.**
  - `releve-zot.sh` (script manuel) rangera `builds/builders/sbuild-debian12` en « builder » (ligne 32).
  - B ne lance ni l'un ni l'autre.
- **Autres lecteurs du catalogue** (`repo ls`, `_catalog`, `PREFIXES`, toutes briques, `resultats/` exclus) :
  - `horodater.sh` (ci-dessus), `releve-zot.sh` et `recalcul.py` (la 20) ;
  - des comptes dans des scripts manuels : `07a/plateforme.sh` (lignes 1468 et 1494), `05/s1.sh` (ligne 1499), et les scripts de la 16.

  Aucun ne suppose une liste fermée de dépôts sous `builds/builders`.
- **Disque de `sc-build`.** La série `disque_utilise_ratio` vient de `19b-journalisation/systemd/disque-metriques.sh`, et ses règles et tests ne la connaissent que sous `instance="local"`. Par lecture, elle n'existe que pour `sc-stockage`. **Le disque de `sc-build` n'est pas consultable dans Grafana** : c'est une limite, qui n'est pas mesurée ici.
- **Bornes E8.** Celles de `pipeline-go.sh` (lignes 322 à 324) ont été fixées sur trixie : tmpfs entre 1198 et 1208 Mo, puis entre 1599 et 1609 Mo. Le banc bookworm a donné **1191 et 1581 Mo** (`d12-t-banc.log`, lignes 78 et 79) : **elles ne tiennent pas pour B**. B prendra ses attendus dans le journal du banc.
- **Volume du PVC**, d'après le banc (lignes 23, 38, 47 et 81) : miroir trixie 165 534 401 octets, arbre bookworm 138 626 385, archive Go 66 999 944, `image.tar` 972 523 520. Le total est de **1 343 684 250 octets**, sous les 2 Gi (2 147 483 648) ; la marge est d'environ 0,80 Go.
- **Valeurs**, lues dans les fichiers, jamais recopiées :
  - les bundles neufs, dans les lignes `BUNDLE POUSSÉ` de `d12-t2-bundles-taches.log` et `d12-t2-bundles-pipeline.log` ;
  - le sha256 du fichier signé, dans `d12-t2-signer-pipeline.log` ;
  - les épingles en service (`0af5fd86`, `b4635986`, `d21931f3`), dans le fichier signé lui-même, comparées aux sources de R ;
  - les attendus du banc (couches, manifeste, tmpfs, résultats d'instantané), dans `d12-t-banc.log` ;
  - les valeurs du témoin, dans `r-reconstruction-reconstruction.log` et `r-predictions.md`.

## Étapes du script (écrit après l'accord)

Script prévu : `d12-b.sh`, journaux `resultats/d12-b-<étape>.log`. Il refusera de tourner si le journal existe, et chaque étape aura sa ligne de fin, écrite seulement sans écart. L'étape `build` exigera le journal de `sec` suivi par git, égal à `HEAD` et terminé. C'est la garde de T2.

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : valeurs, fichier signé, témoin dans un Zot jetable, PipelineRun rendu sans appel au cluster ; arrêt fermé si un contrôle échoue | aucun (préparation) |
| `build` | cluster (`builds`), Zot, Grafana : lectures avant, témoin de provenance, dry-run serveur, un PipelineRun, lectures après | **accord** : liste ci-dessous |

Différences de forme avec `r-reconstruction.sh` :

- **cinq TaskRuns** ;
- les pods sont choisis par `tekton.dev/pipelineTask`, puisque `prefetch` et `prefetch-chroot` portent la même étiquette `tekton.dev/task=prefetch-deb` ;
- les bornes viennent du banc ;
- le témoin est joué sur la provenance de R.

## Prédictions

### `sec` (hôte seul)

- **B-1** Une seule ligne `BUNDLE POUSSÉ` par nom dans les deux journaux de T2. Le sha256 du fichier signé de la pipeline est égal à celui de `d12-t2-signer-pipeline.log`. `tkn pipeline verify` l'accepte avec la clé publique des tâches.
- **B-2** Épingles du fichier signé, lues par nom de tâche :
  - `prefetch` → `0af5fd86` ;
  - `prefetch-chroot` → `c97c73d4` ;
  - `preparer` → `b4635986` ;
  - `construire` → `fda4f065` ;
  - `publier` → `d21931f3`.

  Le fichier ne contient aucune occurrence de `4a50d537` (le `construire-builder` de trixie), `ee7e49ac`, `4dac0609`, `7378260c`, `271dbb2f` ni `4e91e6d9`.
- **B-3** Témoin : le fichier signé, poussé dans un Zot jetable sous `TZ=Europe/Paris`, redonne `433eeb03…`.
- **B-4** Le PipelineRun rendu ne diffère de celui de R (`r-16-builder-1`, bundle `4e91e6d9`) que par deux chemins JSON : `metadata.name` et la valeur du paramètre `bundle`. Le `taskRunSpecs` Kata de `construire` est présent.

### `build` (cluster, Zot, Grafana)

**Avant**

- **B-5** Arrêt fermé si l'un de ces points manque : le PipelineRun `b-16-d12-builder-1` n'existe pas ; `builds/builders/sbuild-debian12` est **absent** (`NAME_UNKNOWN`) ; les trois étiquettes `16-d12` renvoient les digests des lignes `BUNDLE POUSSÉ`. Le catalogue est relevé (liste triée gardée pour B-16) : **162** dépôts sont prédits, comme à la fin de T2. Ce compte est mesuré, **sans arrêt** : d'autres sessions écrivent dans ce Zot.
- **B-6** Sous `builds/builders/sbuild-debian13`, `627a3614` garde **4** couches `.att`, toutes vérifiées par la clé de Chains. Ses referrers d'horodatage sont au nombre de **4**. Ce sont les valeurs de la fin de R, et rien ne les a touchées depuis, par lecture. Confiance haute. Ces comptes sont mesurés **sans arrêt** ; B-20 se juge contre les valeurs lues ici.
- **B-7** **Témoin**, avec arrêt fermé avant le `create`. Les contrôles de B-15 sont joués sur la provenance de PipelineRun de R (`invocationId` `0f34ada5…`), avec les valeurs de R. Elle doit citer :
  - la pipeline `4e91e6d9` ;
  - les tâches `0af5fd86`, `4a50d537`, `b4635986` et `d21931f3` ;
  - la graine `627a3614`, par digest.

  Elle ne doit citer aucun des bundles neufs (`433eeb03`, `c97c73d4`, `fda4f065`). Prédit : conforme, confiance haute (relevé de R-14 et R-15).
- **B-8** Dry-run serveur du PipelineRun : admis. Il ne résout pas les bundles (constat de T2).

**PipelineRun**

- **B-9** `b-16-d12-builder-1` réussit (`True|Succeeded`) en moins de 15 min ; la borne est de 3600 s. R a mis 312 s et le banc 414 s. `prefetch-chroot` attend `prefetch` : il faut compter 175 s plus 19 s au banc.
- **B-10** **Première résolution réelle** des trois bundles de T par la VerificationPolicy : admise. Confiance moyenne-haute (signatures acceptées à l'envoi 2, même clé et même motif que C2, C3 et R).
- **B-11** Cinq TaskRuns réussis, avec leurs pods sur `sc-build`. `runtimeClassName` vaut `kata` pour `construire` seule.
  - Ordre : `prefetch` et `preparer` en parallèle ; `prefetch-chroot` après `prefetch` ; `construire` après les trois ; `publier` à la fin.
  - L'image d'étape de `prefetch`, de `prefetch-chroot` et de `construire` est `plateforme/graines/sbuild-debian13@627a3614…`. L'`imageID` rapporté est lu et écrit au journal : prédit `builds/builders/sbuild-debian13@627a3614`, comme en R, confiance moyenne-haute.
  - Le pod de `prefetch-chroot` porte `tekton.dev/task=prefetch-deb`. La politique de sortie `prefetch-deb-sortie` s'y applique donc, comme au banc (T-9), sans être modifiée. Confiance haute.
- **B-12** Journal de `prefetch` : `uid=65532`, `apt 3.0.3`, `miroir : 199 paquets, 133065812 octets`. Confiance haute (V, R, banc).
- **B-13** Journal de `prefetch-chroot`, comparé au banc :
  - deux `InRelease` (`77737fa4…` et `ae07932d…`) et 4 index aux sha256 du banc ;
  - `miroir : 141 paquets, 107382124 octets` ;
  - 123 `.deb` sous `pool/main`, 18 sous `pool/updates` ;
  - deux résultats, `INSTANTANE_ARTIFACT_INPUTS` et `INSTANTANE_SECURITE_ARTIFACT_INPUTS`, égaux à ceux du banc.

  C'est la **première substitution par Tekton** des deux paramètres neufs et de la liste de 141 lignes. Confiance moyenne-haute (paramètres égaux à l'octet aux fichiers du banc, contrôlés à l'envoi 2).
- **B-14** Journal de `construire`, comparé au banc ligne à ligne :
  - quatre témoins réseau en échec ; trois workspaces refusent l'écriture, dont `chroot`, **monté par Tekton pour la première fois** (sous-chemin `bookworm/miroir`) ;
  - les deux miroirs et l'archive Go revérifiés ;
  - **couche racine `999a0ae4…`**, 287 874 560 octets : témoin de non-régression. Confiance haute ;
  - chroot sans Go `233a2b4f…`, avec Go `a63a4833…`, **couche du chroot `1690067a…`** (684 636 160 octets), `image.tar` de 972 523 520 octets. Confiance moyenne-haute : une seule construction bookworm (le banc), mais V puis R ont redonné au bit près, sous Tekton, le digest des pods nus ;
  - `sources.list` du chroot à deux lignes, et **0 ligne émise `^ *W:`** (motif corrigé après T-13) ;
  - tmpfs à 275, 694, 1191 et 1581 Mo (± 10 Mo), `memory.peak` entre 1 800 613 889 et 6 442 450 944 octets (borne de `pipeline-go.sh` ; banc 2 374 615 040).
- **B-15** **Critère** : `DIGEST_CONSTRUIT` = `IMAGE_DIGEST` = **`5b257f00…`**, le manifeste du banc. Confiance **moyenne-haute**, pour la même raison qu'en B-14. Le pod de `publier` écrit `publiée : …/builds/builders/sbuild-debian12@sha256:5b257f00… (relue en lecture anonyme)`. Chains signe le PipelineRun et ses cinq TaskRuns.

**Après**

- **B-16** Différence des deux listes triées du catalogue : **un seul nom neuf**, `builds/builders/sbuild-debian12`, et aucun nom retiré (162 → 163 si B-5 a lu 162). Un autre nom neuf, écrit par une autre session, serait relevé sans être compté. `5b257f00` y est servi en lecture anonyme, **sans étiquette** de version.
- **B-17** L'étiquette `.att` de `5b257f00` sous `sbuild-debian12` porte **2** couches, toutes deux vérifiées par la clé de Chains : la provenance du PipelineRun et celle du TaskRun `publier`. Confiance moyenne (rythme de C6 et de R, mais premier sujet dans un dépôt neuf). Une seule a l'`invocationId` du PipelineRun (son uid sera écrit au journal). Ses champs :
  - `predicateType`, `buildType` et `builder.id` égaux à ceux du témoin ;
  - sujet `builds/builders/sbuild-debian12@5b257f00…`.

  Le `.sig` est relevé, **non jugé** (R en avait 1).
- **B-18** Dépendances résolues de cette provenance, cherchées aussi dans les contenus décodés :
  - elle cite la pipeline `433eeb03`, les tâches `0af5fd86`, `c97c73d4`, `b4635986`, `fda4f065` et `d21931f3`, l'archive Go `2dfbca42` et `outils-horodatage`. **Les deux bundles nommés `prefetch-deb` (`0af5fd86` et `c97c73d4`) doivent être cités tous les deux** : le contrôle de R en attendait un seul par nom, celui de B les cherche par digest ;
  - elle cite les **trois `InRelease`** : `0584fba3` (trixie, confiance haute, comme R), `77737fa4` (bookworm) et `ae07932d` (`bookworm-security`). Pour ces deux derniers, la confiance est **moyenne**, pour deux raisons neuves : deux TaskRuns émettent le même nom de résultat, `INSTANTANE_ARTIFACT_INPUTS`, et `INSTANTANE_SECURITE_ARTIFACT_INPUTS` n'a jamais été employé. Un manque serait un écart, qui ne bloque pas le critère ; il serait lu comme une limite de la provenance ;
  - elle cite la graine **par le digest `627a3614`**. Son nom est relevé : je prédis `builds/builders/sbuild-debian13`, ce qui ne sera **plus le nom du sujet**. Confiance moyenne-haute (imageID de R) ;
  - elle ne cite ni `4a50d537`, ni `4e91e6d9`, ni `271dbb2f`, ni `ee7e49ac`, ni `4dac0609`, ni `7378260c`.
- **B-19** La clé des tâches est refusée sur ces attestations (témoin négatif).
- **B-20** `627a3614`, sous `sbuild-debian13`, est inchangé : 4 couches `.att` et 4 referrers d'horodatage, comme en B-6. B n'écrit pas dans ce dépôt.
- **B-21** Horodatage : dans les 5 min qui suivent la signature, les referrers de `5b257f00` dans `horodatage/bundles` (lecture anonyme) passent de 0 à **2**, soit le nombre d'enveloppes de B-17. Confiance moyenne-haute : C6 et R ont fait de même, et le CronJob énumère les dépôts (lecture de `horodater.sh`).
- **B-22** Grafana (compte auditeur), relevé quelques minutes après la fin, délai d'ingestion oblige :
  - Loki : des lignes pour chacun des cinq pods de tâches (`{espace="builds", pod=…}`, compte seulement). Seule la présence est prédite, pas le total ;
  - audit de Zot citant `builds/builders/sbuild-debian12` : **hausse** depuis 0 sur la fenêtre de B. La hausse est prédite, pas le total ;
  - Prometheus : `disque_utilise_ratio` de `sc-stockage` en hausse **d'environ 0,016**, entre 0,010 et 0,025. C'est une **extrapolation** : la couche du chroot (684 636 160 octets) rapportée aux 40 110 Mio du système de fichiers, la couche racine étant dédupliquée. Sans déduplication, ce serait environ 0,023.
- **B-23** Objets laissés :
  - le PipelineRun, ses cinq TaskRuns et son PVC de 2 Gi sont **gardés**, comme pour C6 et R. Leurs uid sont écrits au journal ;
  - le PVC occupera environ 1,34 Go sur `sc-build`. C'est le troisième PVC gardé depuis C6 ; le disque de `sc-build` n'est ni lu ni consultable dans Grafana ;
  - rien n'est retiré dans le cluster ni dans Zot.

### Branches d'échec, écrites d'avance

Chacune est une **décision** avec toi. Aucune ne touche à la politique de Zot, à la VerificationPolicy ni à la liste de la porte.

Le prix d'un défaut des objets signés est déjà écrit dans [`d12-t2-predictions.md`](d12-t2-predictions.md) (« Prix d'un défaut vu à B »). `16-d12` ne se déplace jamais : il faudrait une **étiquette neuve** (par exemple `16-d12-2`), trois signatures et six poussées. Les bundles fautifs resteraient servis, sans référence.

- **Résolution refusée** (VerificationPolicy ou résolveur). La raison se lit dans les conditions du PipelineRun et des TaskRuns ; les Events ne sont pas lus.
  - Si la pipeline `433eeb03` est refusée, le PipelineRun échoue sans pod.
  - Si c'est `c97c73d4` ou `fda4f065`, les tâches déjà résolues ont pu tourner. Rien n'est publié.
- **Validation de la pipeline ou substitution refusée par Tekton** (paramètre, résultat, workspace `chroot`) : défaut des objets signés, au prix ci-dessus. Rien n'est publié.
- **Échec de `prefetch-chroot`** (sortie vers `/archive/debian-security/`, instantané) : la politique en service est lue, sans être modifiée. Rien n'est publié.
- **Échec de `construire`** (Kata, montage, mmdebstrap) : rien n'est publié.
- **Disque de `sc-build` plein** : échec fermé d'une tâche, rien n'est publié. Le dépôt ne fixe aucune limite de taille au stockage `local-path` (lu : `08-trust-plane/distro.sh`, lignes 9 à 32, et `construction.sh`, ligne 336, ne parlent que de son espace et de son nœud). Que `local-path` n'impose pas les 2 Gi demandés n'est **pas vérifié** ; si c'est le cas, la limite réelle est le disque du nœud, qui n'est pas lu.
- **Publication refusée** (403 de `poc-images` à la création du dépôt). Le critère se lit dans `DIGEST_CONSTRUIT`, mais il n'y a **pas de provenance signée** de l'image.
- **Digest différent de `5b257f00`** : écart. `publier` ne compare rien : **l'image différente sera publiée et signée** sous `sbuild-debian12`, sans étiquette, et sans retrait possible (aucun compte n'a `delete`). Les couches sont lues dans le journal de `construire` et comparées au banc, sans téléchargement :
  - si la couche racine diffère de `999a0ae4`, la copie est en cause (comme au banc) ;
  - si c'est la couche du chroot, l'écart vient de ce qui sépare Tekton du banc : chemins, environnement, montage.

  La suite (L2, D) attend alors la décision.

## Effets ailleurs, par lecture

- **Porte** : la porte reste hors de cette brique, et elle ne juge pas l'image de build (`porte.rego` de la 08, lignes 87 et 88). Les bundles neufs ne sont dans aucune liste.
- **Deb en service** : `construire-deb` garde `builds/builders/sbuild-debian13@627a3614`, par digest. Rien ne change pour lui.
- **La 20** : aucun KPI ne change (produits fixés, `N_SUJETS = 4`). Le prochain `releve-zot.sh` comptera un sujet « builder » de plus.
- **Rejeu de zéro** : `rejeu-bloc.sh` ignore `16-d12` et `sbuild-debian12`. Un rejeu de zéro **perdrait** ce dépôt. C'est une limite, à traiter avec l'entrée de Debian 12 au rejeu, qui reste une décision à part.
- **Horodatage** : il prend le dépôt neuf sans réglage (B-21).

## Suite après B

- **L2** : le verrou, résolu par l'apt 2.6.2 du chroot bâti, sur l'index gardé sous `16/d12`. Il faudra le chroot de `5b257f00` : la manière de l'obtenir (couche tirée du vrai Zot, ou reconstruction locale) est à prédire à L2.
- Ensuite viendront P, D, Q et S.

## Temps

B est prévu à **environ 1 h 30** : préparation, script, relecture, passage et consignation. R avait pris 23 min 21 s, sans la préparation. Le temps de la 16 reste loin de l'estimation de 4 pw.

## Accord demandé (un seul envoi)

Lancer `build`. Cela couvre, et rien d'autre :

- **cluster**, dans l'espace `builds` :
  - `kubectl create --dry-run=server`, puis `create`, du PipelineRun `b-16-d12-builder-1` ;
  - ce que Tekton crée pour lui : son PVC de 2 Gi, gardé sur `sc-build` ; ses **cinq pods** de tâches, dont **un pod Kata privilégié** (`construire` : root, tmpfs) ; probablement le pod de l'affinity assistant, que Tekton crée et retire lui-même ;
  - les lectures `get` du PipelineRun, des TaskRuns, des pods (par l'étiquette `tekton.dev/pipelineRun`, `imageID` compris) et du PVC, et les `logs` des pods de tâches ;
  - ni `get events`, ni **aucun `delete`** ;
- **sorties réseau** des deux pods de prefetch vers `snapshot.debian.org`, en HTTP, DNS compris : `/archive/debian/` (trixie et bookworm) et `/archive/debian-security/`. Elles passent par la politique en service, sans la modifier ;
- **Zot** :
  - la lecture de l'archive Go par `preparer`, et les tirages de la graine et d'`outils-horodatage` par le nœud ;
  - l'**écriture** par `publier-image` (compte `poc-images`) du manifeste et des blobs dans le **dépôt neuf `builds/builders/sbuild-debian12`**, par digest ;
  - les lectures anonymes : catalogue, étiquettes `16-d12`, dépôts `sbuild-debian12` et `sbuild-debian13`, `horodatage/bundles` ;
- les **signatures de Chains** et leurs écritures `.att` et `.sig` ;
- l'**horodatage automatique** qui suit : le CronJob `horodatage` en service écrira dans `horodatage/bundles` ;
- `cosign verify-attestation`, avec la clé de Chains et avec la clé publique des tâches ;
- **hôte** : le Zot jetable de `sec` (processus local, effacé) ;
- **Grafana**, compte auditeur : Loki (comptes seulement) et Prometheus ;
- les commits locaux des journaux, sans poussée git.

Ni ssh, ni VM, ni téléchargement de couche, ni signature par la clé des tâches.

**Relecture** : le conseiller a relu ces prédictions après `72bbddb4`. Ses retouches sont faites ici : origine des sujets de la 20, comptes de B-5 et B-6 mesurés sans arrêt, liste du catalogue comparée en B-16, deux bundles `prefetch-deb` et confiance des `InRelease` en B-18, `.sig` non jugé, branche du disque de `sc-build`, couche racine rangée sous « digest différent ». **Elles ne sont pas relues.**

**À relire avant poussée** : ce fichier porte `sc-stockage.poc.test` et le nom du nœud `sc-build`. Le script sera écrit après l'accord, commité, relu par le conseiller, recommité, puis `sec` sera joué d'abord, avec arrêt fermé avant tout appel au cluster.

**Autre option** : « Pas maintenant ». B attend, et rien ne change dans le cluster ni dans Zot.

## Accord

« Lancer B (Reco.) » : question posée à 19:12:32Z, réponse à 19:46:24Z.

## Résultats (passages du 07/12)

**0 écart sur ce que le script juge, aucun écart d'accord.** Quelques clauses ne sont pas mesurées par B : voir le complément en fin de fichier. Les heures sont lues dans les journaux.

| Étape | Passage | Début → fin | Commit du journal | Résultat |
|---|---|---|---|---|
| `sec` | 1 | — | `95261cb0` | arrêt fermé à la lecture des valeurs : `PIPE_BUILDER` réécrit par C5 dans `rejeu-bloc.sh`. Journal gardé en [`d12-b-sec-passage1.log`](d12-b-sec-passage1.log) ; correctif dans le même commit |
| `sec` | 2 | 19:59:14Z → 19:59:16Z | `96dd8e6f` | 83 OK : B-1 à B-4 conformes, témoin de la comparaison au banc tenu ([`d12-b-sec.log`](d12-b-sec.log)) |
| `build` | 1 | 19:59:26Z → 20:10:18Z | `e1f6d38a` | 166 OK, 0 écart ([`d12-b-build.log`](d12-b-build.log)) |

| Prédiction | Mesure |
|---|---|
| B-1 à B-4 | conformes (`sec`) ; rendu de B égal à celui de `sec` (`0acc610f…`) |
| B-5 | `b-16-d12-builder-1` et `sbuild-debian12` absents ; trois étiquettes `16-d12` égales aux bundles ; **162** dépôts (prédit 162) |
| B-6 | **4** couches `.att` vérifiées et **4** referrers d'horodatage sous `sbuild-debian13` (prédit 4 et 4) |
| B-7 | témoin conforme sur la provenance de R : `4e91e6d9`, `0af5fd86`, `4a50d537`, `b4635986`, `d21931f3`, graine par digest ; aucun des trois bundles neufs |
| B-8 | dry-run serveur admis |
| B-9 | `True\|Succeeded`, **468 s** entre `startTime` et `completionTime` du PipelineRun (borne 900 s ; banc 414 s, R 312 s). Les heures 19:59:27Z et 20:07:17Z sont celles où le script a écrit, après le `create` et au relevé de la fin |
| B-10 | **déduit, non relevé** : cinq TaskRuns `Succeeded` sous une VerificationPolicy lue en mode `enforce`, dont le motif couvre les trois bundles de T. La condition de vérification n'a pas été lue |
| B-11 | cinq pods sur `sc-build`, Kata pour `construire` seule ; ordre tenu (`prefetch` et `preparer` en parallèle, `prefetch-chroot` de 20:04:30Z à 20:04:50Z après `prefetch`) ; `imageID` `builds/builders/sbuild-debian13@627a3614` comme prédit ; `tekton.dev/task=prefetch-deb` sur `prefetch-chroot` |
| B-12 | lignes `uid=`, index et `miroir : 199 paquets, 133065812 octets` égales au banc (miroir en 295 s) |
| B-13 | quatre index et `miroir : 141 paquets, 107382124 octets` égaux au banc (16 s) ; résultats `*ARTIFACT_INPUTS` égaux au banc : **première substitution par Tekton** des paramètres neufs tenue |
| B-14 | 13 familles de lignes de `construire` égales au banc, dont couche racine `999a0ae4…`, couche du chroot `1690067a…`, chroots `233a2b4f…` et `a63a4833…`, `image.tar` de 972 523 520 octets ; 0 ligne `W:` ; tmpfs à 275, 694, 1191 et 1581 Mo (égaux au banc) ; `memory.peak` 2 412 978 176 octets (banc 2 374 615 040) |
| **B-15** | **critère tenu** : `DIGEST_CONSTRUIT` = `IMAGE_DIGEST` = `5b257f00…`, le manifeste du banc ; publiée sous `builds/builders/sbuild-debian12` et relue en lecture anonyme ; PipelineRun et cinq TaskRuns signés par Chains |
| B-16 | un seul nom neuf, `builds/builders/sbuild-debian12`, aucun retiré ; `5b257f00` servi en lecture anonyme |
| B-17 | **2** couches `.att`, toutes deux vérifiées par la clé de Chains (prédit 2, confiance moyenne) ; une seule porte l'`invocationId` du PipelineRun ; `predicateType`, `buildType` et `builder.id` égaux au témoin ; sujet `sbuild-debian12@5b257f00…` ; 1 couche `.sig` (relevée, non jugée) |
| B-18 | provenance citant `433eeb03`, les **deux** `prefetch-deb` (`0af5fd86` et `c97c73d4`), `fda4f065`, `b4635986`, `d21931f3`, `2dfbca42`, `c7bebae2` et les **trois `InRelease`** (`0584fba3`, `77737fa4`, `ae07932d`) ; graine par le digest `627a3614`, sous le nom `builds/builders/sbuild-debian13` comme prédit ; aucune des six empreintes exclues |
| B-19 | clé des tâches refusée |
| B-20 | graine inchangée : 4 couches `.att`, 4 referrers d'horodatage |
| B-21 | referrers d'horodatage de `5b257f00` : 0 → **2**, au plus tard à 20:08:09Z (relevé du script, toutes les 15 s) |
| B-22 | relevé à 20:10:17Z, 180 s après la fin : Loki compte 28, 6, 8, 3 et 3 lignes pour `construire`, `prefetch`, `prefetch-chroot`, `preparer` et `publier` ; audit de Zot pour `sbuild-debian12` de 0 à 28 lignes ; `disque_utilise_ratio` de 0,4677 à 0,4846, soit **+0,0169** (extrapolation : environ 0,016) |
| B-23 | PipelineRun (uid `4317d130…`), cinq TaskRuns et PVC de 2 Gi (uid `a277deb9…`, `local-path`, propriétaire le PipelineRun) gardés ; rien n'est retiré |

**Lectures**

- **Ce qui est signé a tourné sous Tekton.** Les trois bundles de T sont résolus sous la VerificationPolicy en mode `enforce` (déduction, voir B-10), les substitutions passent, le second résultat est émis, le workspace `chroot` est monté, et l'ordre est tenu. L'image est égale au bit près à celle du banc.
- **Provenance** : deux TaskRuns émettent le même nom de résultat, et `INSTANTANE_SECURITE_ARTIFACT_INPUTS` était employé pour la première fois. Chains reporte tout de même les trois `InRelease`, sans perte. La réserve de confiance moyenne de B-18 est levée par la mesure.
- **Graine** : la provenance la cite sous `builds/builders/sbuild-debian13`, le nom sous lequel le nœud l'a tirée, et non sous `plateforme/graines/…`, le nom de l'étape. C'est le même constat qu'en R.
- **Pic échantillonné du tmpfs** : 395 Mo sur 56 relevés, contre 395 Mo sur 67 au banc, alors que les relevés par étape montent à 1581 Mo. **Non expliqué**, égal au banc, non jugé.
- **Durée** : 468 s, contre 414 s au banc. Le miroir de `prefetch` a pris 295 s, contre 175 s au banc (B-9). Il dépend du réseau et du dépôt distant, et la cause n'est pas mesurée. Seule la borne de 900 s est jugée.
- **Disque de `sc-build`** : il n'est toujours ni lu ni dans Grafana. C'est le troisième PVC gardé.
- **Rejeu de zéro** : ce dépôt serait perdu (voir « Effets ailleurs »). La décision reste à part.

**Temps** : deux segments, sans compter la pause entre la question et la réponse. Prédictions, de 19:03:15Z à 19:12:32Z (9 min 17 s). Script, relectures et passages, de 19:46:24Z à 20:10:18Z (23 min 54 s). **B, jusqu'à la fin de `build` : 33 min 11 s**, pour une estimation d'environ 1 h 30. La consignation n'est pas comptée.

**Relectures** : le conseiller a relu les prédictions (après `72bbddb4`) et le script (après `c3e59b44`). Trois séries de retouches n'ont pas été relues avant le lancement : celles de `cdde86ed`, de `d9b0b283` et le correctif `95261cb0`.

**Suite : L2**, le verrou résolu par l'apt 2.6.2 du chroot bâti, sur l'index gardé sous `16/d12`. Le chroot vient de `5b257f00` : il faudra prédire à L2 comment l'obtenir. Ensuite viendront P, D, Q et S.

## Complément après la relecture du conseiller (après `38a4fc0b`)

**Corrigé en place** : B-9 (origine des 468 s), B-10 (déduction, et non mesure), B-21 (« au plus tard »), le pic du tmpfs (non expliqué). Dans le README, la phrase « elle ne cite aucun bundle de trixie » était **fausse**. La provenance cite `0af5fd86`, `b4635986`, `d21931f3` et l'`InRelease` de trixie `0584fba3`, qui sont communs aux deux pipelines. Ce qui est mesuré, c'est l'absence de `4e91e6d9`, `4a50d537`, `271dbb2f`, `ee7e49ac`, `4dac0609` et `7378260c`. La phrase est réécrite. docs/03 est aligné sur B-10.

**Clauses non mesurées par B** (aucune ligne `OK` ne les porte) :

| Clause | État |
|---|---|
| B-10, condition de vérification des bundles | non relevée ; déduite du succès en mode `enforce`. Le dossier de travail `16/b`, effacé par le `trap` à la sortie (20:10:18Z), ne gardait de JSON qu'en cas d'écart (`16/b-pieces`, non créé) |
| B-13, 123 `.deb` sous `pool/main` et 18 sous `pool/updates` | non mesurés : la tâche ne les compte pas, seul le conteneur `resultat` du banc le faisait. La ligne `miroir : 141 paquets, 107382124 octets` et les quatre index sont égaux au banc |
| B-14, `sources.list` à deux lignes | non lu dans B. Il est **déduit** de l'égalité de la couche du chroot `1690067a…` avec celle du banc, où T-13 l'avait lu |
| B-14, trois workspaces qui refusent l'écriture | seul `entrees` est relevé (`écriture refusée`). Pour `chroot` et `go`, c'est **déduit** du code de la tâche : [`construire-builder.yaml`](../debian12/taches/construire-builder.yaml), lignes 78 et 129, sort en échec si l'écriture réussit |
| B-16, « sans étiquette de version » | non relevé |
| B-23, uid des cinq TaskRuns | non écrits au journal : seuls ceux du PipelineRun et du PVC le sont |

**Vérifié** : les 175 s du miroir de `prefetch` au banc sont lues dans `d12-t-banc.log`, ligne 20. **Dossier de travail** : `~/.cache/supply-chain-poc/16/b` n'existe plus (effacé par le script) ; `16/b-pieces` n'a pas été créé.

Ce complément n'est pas relu.
