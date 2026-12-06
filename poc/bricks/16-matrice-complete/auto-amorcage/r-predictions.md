# Chantier d'auto-amorçage, R : prédictions

Préparé le 06/12/2026, à partir de 20:19:45Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et de l'hôte seulement. Aucune requête, ni Zot, ni cluster, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture**. Il a demandé trois lectures (poussée d'un digest déjà servi par `poc-images`, lecteurs des `.att` du builder, corps de `purger_pr`), le retrait de E12, un témoin avant le `create`, l'`imageID` lu dans le script et pas de téléchargement des couches.

## Ce que fait R

R reconstruit la graine **une fois**, par la pipeline signée en C3 (`tekton/pipelines/builder-sbuild@4e91e6d9…`). Ses tâches `prefetch` (`prefetch-deb@0af5fd86…`) et `construire` (`construire-builder@4a50d537…`) ont la graine pour image (C2). `preparer` (`preparer-builder@b4635986…`) et `publier` (`publier-image@d21931f3…`) sont inchangées depuis la 07d. Le digest publié est comparé à la graine `627a3614…`.

C'est la seconde condition du cadrage ([`c-cadrage.md`](c-cadrage.md), réponses 1 et 2 du 05/12) : `prefetch-deb@4dac0609` (C6 a rempli la première condition) et `construire-builder@ee7e49ac` ne sortiront de la liste de la porte, à la pose unique de C4 et C5, que si R reproduit `627a3614`.

R ne touche ni `taches.yml`, ni la ConfigMap de la porte, ni `rejeu-bloc.sh`, ni les 06, 07d, 08 et 09. Le PipelineRun `s5-07d-builder-1` du rejeu du 01/12 et celui de C6 ne sont pas touchés.

## Lectures faites avant l'écriture

- **Pipeline signée** (`pipelines/builder-sbuild.signee.yaml`, C3) : quatre tâches. `prefetch` et `preparer` d'abord, puis `construire` après les deux, puis `publier`. Paramètres de `construire` : instantané, InRelease, `amorce` (liste hors ligne), `sde` = `1789199741`, `inclure`, `go-sha256`. `publier` pousse vers `builds/builders/sbuild-debian13`. Un seul workspace, `sortie`.
- **Forme du PipelineRun.** `pr_json` de `07d/pipeline-go.sh` (lignes 263 à 272) : espace `builds`, résolveur `bundles`, PVC de **2 Gi**, compte `build`, nœud `zone=build`, et **Kata pour la seule tâche `construire`** (`taskRunSpecs`). Le rejeu l'a jouée telle quelle (`rejeu-bloc.sh`, ligne 26, B7). R extraira `pr_json` et `fin_pr` seulement. `etape_pipeline` appelle aussi `purger_pr` (ligne 289), qui **supprime** des PipelineRuns et des TaskRuns (`08-trust-plane/commun.sh`, lignes 114 à 122) : R ne l'appelle pas. Le nom `r-16-builder-1` est neuf.
- **Poussée d'un digest déjà servi.** `627a3614` est déjà servi sous `builds/builders/sbuild-debian13` (G1). `publier-image` pousse **par digest** (`oras cp … "$IMAGE@$DIGEST"`, script signé, `08-trust-plane/politique/taches/publier-image.signee.yaml`), avec le Secret `zot-images`, soit le compte `poc-images`. Ce compte a `create` sous condition « pas d'étiquette », et **pas `update`** (`08-trust-plane/stockage/zot.json`, lignes 97 à 118, fichier du dépôt).
  - **Précédent mesuré** : `f3-construire.log` (03, lignes 26 et 28, 03/11 à 19:28:14Z). `publier-image` a republié par `poc-images` un manifeste de `builds/sample-app` qui existait déjà. Le PipelineRun a réussi et une écriture a été comptée, « non jugée : le manifeste existe déjà ».
  - La règle actuelle de `zot.json` date du 30/10 (`b7861b2e`), et le dernier commit qui touche ces lignes du 03/11 au matin (`94681432`). Le précédent est **postérieur** à la règle.
  - Confiance **moyenne-haute** : ce précédent a plus d'un mois, et la version de Zot n'a pas été relue depuis.
- **Lecteurs des `.att` de `builds/builders/sbuild-debian13`.**
  - `releve-zot.sh` de la 20 (ligne 105) demande **au moins une** provenance par sujet.
  - `rejeu-bloc.sh` (ligne 203) et `verifier_deb.py` (ligne 34) citent le builder par son nom et son digest dans les dépendances du deb. Ils ne comptent pas ses enveloppes.

  Aucun script lu ne suppose « une seule » provenance pour la graine. Je n'ai pas relu les alertes de la 20.
- **Porte.** Elle ne juge pas l'image de build (`porte.rego` de la 08, lignes 87 et 88 ; lecture d'E0). La nouvelle provenance cite des tâches hors de la liste jusqu'à C4 : **aucun verdict ne change**, par lecture.
- **Deb en service.** `construire-deb` a pour image `builds/builders/sbuild-debian13@627a3614`, par digest. Si R redonne `627a3614`, rien ne change pour lui. Sinon, le nouveau manifeste reste sans étiquette, et le deb n'est pas touché.
- **Horodatage automatique.** Le CronJob `horodatage` (`PREFIXES=builds`, relu en C6) horodatera les enveloppes neuves de `builds/builders`, et écrira dans `horodatage/bundles`.
- **Enveloppes actuelles.** G1 a vérifié **2 enveloppes valides** sur `627a3614` le 05/12 (`g1-graine.log`, lignes 34 à 37). Le rejeu du 01/12 n'a joué qu'un seul PipelineRun du builder. C'est le même rythme que C6, avec deux enveloppes par PipelineRun : celle du PipelineRun et celle du TaskRun `publier`, qui a les résultats `IMAGE_URL` et `IMAGE_DIGEST`. Le compte actuel sera lu avant le `create`.
- **Précédents des valeurs.**
  - Le rejeu du 01/12 (`07d/resultats/rejeu-bloc-go-amont-3/builder.log`, lignes 50 à 57) a donné les valeurs E2 à E7 de la 07d. Le script les lira dans ce journal, sans les recopier.
  - V (`v-banc-banc.log`) a joué le prefetch dans la graine : `apt 3.0.3` (ligne 13), **199 paquets, 133065812 octets** (ligne 16), comme au rejeu.
  - V a aussi joué la construction **sous Kata dans la graine**, et a obtenu le manifeste `627a3614` (ligne 84), avec des `dpkg/status` égaux (lignes 86 et 87). Ses pods, Kata compris, avaient des lignes dans Loki (lignes 88, 91 et 92).
- **Nom de la graine dans la provenance** (écart de C6-16). En C6, le pod demandait `plateforme/graines/…`, mais kubelet a rapporté `imageID` = `builds/builders/sbuild-debian13@627a3614`. `sc-build` tenait déjà ce contenu sous ce nom : V l'avait tiré sous `builds/builders` (`v-banc.sh`, ligne 64), et la tâche `construire-deb` a ce nom pour image (`07d/deb/construire-deb.signee.yaml`, lu par `yq`). Le pod `construire` tourne **sous Kata**, et son `imageID` n'a jamais été lu. Le nom n'est donc pas prédit avec confiance. R cherchera la graine **par digest** dans les dépendances, et relèvera le ou les noms.
- **Valeurs** lues dans les fichiers, jamais recopiées :
  - le bundle de la pipeline, dans la ligne `BUNDLE POUSSÉ builder-sbuild` de `c3-pipelines-bundles.log` ;
  - les bundles des tâches de C2, dans les lignes `BUNDLE POUSSÉ` de `c2-taches-bundles.log` ;
  - `preparer-builder` et `publier-image`, dans le fichier signé de C3 (épingles), comparées à `PB` et `PU` de `pipeline-go.sh` ;
  - les anciennes références, dans `PIPE_BUILDER` de `rejeu-bloc.sh` (ligne 85), et `CB`, `PF` de `pipeline-go.sh` (lignes 54 et 57) ;
  - l'archive Go, dans `GO_ARCHIVE` de `pipeline-go.sh` (ligne 60) ;
  - le digest attendu et les valeurs E2 à E7, dans `builder.log` du rejeu ;
  - le sha256 du fichier signé, dans `c3-pipelines-signer.log`.

## Étapes du script (écrit après l'accord)

Script prévu : `r-reconstruction.sh`, journal `r-reconstruction-<étape>.log`. Il refuse de tourner si le journal existe, et écrit une ligne de fin à chaque étape.

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : valeurs, fichier signé, témoin dans un Zot jetable (127.0.0.1:5078, processus local, effacé), PipelineRun rendu sans appel au cluster ; arrêt fermé si un contrôle échoue | aucun (préparation) |
| `reconstruction` | cluster (`builds`), Zot, Grafana : lectures avant, témoin de provenance, dry-run serveur, un PipelineRun, lectures après | **accord** : liste ci-dessous |

## Prédictions

### `sec` (hôte seul)

- **R-1** Valeurs : une seule ligne `BUNDLE POUSSÉ` par nom dans les deux journaux. Le sha256 du fichier signé est égal à celui de `c3-pipelines-signer.log`. `tkn pipeline verify` l'accepte avec la clé publique des tâches.
- **R-2** Épingles du fichier signé, lues par nom de tâche :
  - `prefetch` → `0af5fd86` et `construire` → `4a50d537`, égales aux lignes de C2 ;
  - `preparer` → `b4635986` et `publier` → `d21931f3`, égales à `PB` et `PU`.

  Aucune occurrence de `ee7e49ac`, `4dac0609`, `7378260c` ni `271dbb2f`.
- **R-3** Témoin : le fichier signé, poussé dans le Zot jetable, redonne `4e91e6d9…`.
- **R-4** PipelineRun rendu par `pr_json` extrait de `pipeline-go.sh`, comparé au rendu de la même fonction avec le nom `s5-07d-builder-1` et le bundle `PIPE_BUILDER`. Le JSON ne diffère qu'en deux chemins : `metadata.name` et la valeur du paramètre `bundle`. Le `taskRunSpecs` Kata de `construire` est présent dans les deux.

### `reconstruction` (cluster, Zot, Grafana)

**Avant**
- **R-5** Le PipelineRun `r-16-builder-1` n'existe pas. `627a3614` est servi en lecture anonyme sous `builds/builders/sbuild-debian13` et sous `plateforme/graines/sbuild-debian13`.
- **R-6** Couches de l'étiquette `.att` de `627a3614` sous `builds/builders` : compte `A` lu ; `cosign verify-attestation` (clé de Chains) en vérifie `A`. **Prédit : `A` = 2**, confiance moyenne-haute (G1, rien depuis par lecture). Couches de `.sig` : compte lu. Sous `plateforme/graines`, les comptes `.att` et `.sig` sont lus, pour R-18. Referrers de `627a3614` dans `horodatage/bundles` (lecture anonyme) : compte lu, pour R-20.
- **R-7** **Témoin**, arrêt fermé avant le `create` : les contrôles de R-14 et R-15 sont joués sur l'enveloppe de PipelineRun actuelle (rejeu du 01/12), avec les valeurs de la 07d. Elle doit citer :
  - la pipeline `271dbb2f`, et les tâches `ee7e49ac`, `4dac0609`, `b4635986` et `d21931f3` ;
  - l'amorce `7378260c`, trouvée par digest.

  Prédit : conforme, confiance haute (lu en C6 pour la fermeture, et en `c-lectures-2.log` pour cette provenance).
- **R-8** Dry-run serveur du PipelineRun : admis.

**PipelineRun**
- **R-9** `r-16-builder-1` réussit (`True|Succeeded`) en moins de 15 min ; la borne est de 3600 s.
  - Au rejeu, il a mis 3 min 13 s, mais le prefetch de C6 a pris 169 s contre 24 s au rejeu.
  - Celui de V, avec la liste du constructeur, a pris 343 s.
- **R-10** Quatre TaskRuns réussis, pods sur `sc-build`. `runtimeClassName` vaut `kata` pour `construire` seule, et reste vide pour les trois autres. `prefetch` et `preparer` tournent en parallèle.
  - Les pods de `prefetch` et de `construire` portent les étiquettes `tekton.dev/task=prefetch-deb` et `construire-builder`, et leur conteneur d'étape a pour image `plateforme/graines/sbuild-debian13@627a3614…`.
  - L'`imageID` rapporté pour ces deux pods est lu dans le script et écrit au journal. **Non prédit.**
- **R-11** Journal de `prefetch` :
  - `uid=65532` ;
  - `apt 3.0.3`, confiance haute (V, C6) ;
  - `miroir : 199 paquets, 133065812 octets`, confiance haute (V, rejeu).
- **R-12** Journal de `preparer`, puis de `construire`, comparé aux lignes E2 à E5 et E7 de `builder.log` :
  - archive Go, mmdebstrap racine, chroot sans Go amont, chroot avec Go amont (et `go version`, `tar`) ;
  - couche du chroot, configuration, `image.tar`.

  Toutes égales, confiance **haute** : V a produit ces valeurs avec la graine, sous Kata, par les mêmes scripts. Les bornes de E8 (tmpfs, `memory.peak`) sont reprises de `pipeline-go.sh`. Elles ont été mesurées avec l'amorce pour image, mais les valeurs de V, avec la graine sous Kata, y tombent : tmpfs `/w` à 1202 et 1604 Mo, `memory.peak` à 2259722240 octets (`v-banc-banc.log`, lignes 58, 59 et 62).
- **R-13** **Critère** : `IMAGE_DIGEST` du PipelineRun = `627a3614…` (valeur E6 de `builder.log`), confiance **haute**. Le pod de `publier` écrit `publiée : … (relue en lecture anonyme)`. Chains signe le PipelineRun et ses TaskRuns.

**Après**
- **R-14** `.att` sous `builds/builders` : `A + 2` couches, toutes vérifiées par la clé de Chains. Confiance moyenne : c'est le rythme de C6 et du rejeu. Une seule a l'`invocationId` du nouveau PipelineRun (son uid est écrit au journal). Champs de cette provenance :
  - `predicateType`, `buildType` et `builder.id` égaux à ceux de l'enveloppe du témoin ;
  - sujet `builds/builders/sbuild-debian13@627a3614…`.

  `.sig` : compte relevé, **non prédit**.
- **R-15** Dépendances résolues de cette provenance, cherchées aussi dans les contenus décodés :
  - elle cite la pipeline `4e91e6d9`, les tâches `0af5fd86`, `4a50d537`, `b4635986` et `d21931f3`, l'archive Go `2dfbca42` et l'InRelease `0584fba3…` ;
  - elle cite la graine **par le digest `627a3614`**. Son ou ses noms sont relevés. Je prédis **`builds/builders/sbuild-debian13`**, donc le nom du sujet lui-même, avec une confiance **moyenne** (écart de C6-16 ; Kata non lu) ;
  - elle ne cite ni `7378260c`, ni `ee7e49ac`, ni `4dac0609`, ni `271dbb2f`.
- **R-16** La clé des tâches est refusée sur ces attestations (témoin négatif).
- **R-17** Les deux enveloppes de R-6 restent : leur compte et leur `invocationId` sont inchangés.
- **R-18** Sous `plateforme/graines/sbuild-debian13`, les comptes `.att` et `.sig` de `627a3614` sont égaux à ceux de R-6 : R n'écrit pas à cet endroit.
- **R-19** Grafana (compte auditeur) :
  - Loki : des lignes pour chacun des quatre pods de tâches (`{espace="builds", pod=…}`, compte seulement). Confiance haute, Kata compris, d'après V12 ;
  - audit de Zot citant `builds/builders/sbuild-debian13` : hausse sur la fenêtre de R ;
  - Prometheus : `disque_utilise_ratio` de sc-stockage en hausse de moins de 0,001 si le digest est égal, puisque les blobs sont dédupliqués et que seules des attestations s'ajoutent. S'il diffère, la hausse reste sous un plafond d'environ 0,032 (985 Mo de couches neuves sur 31,5 Go).
- **R-20** Horodatage : dans les 5 min qui suivent la signature, les referrers de `627a3614` dans `horodatage/bundles` (lecture anonyme) augmentent de 2, soit le nombre d'enveloppes neuves de R-14. Le compte d'avant est celui de R-6. Confiance moyenne-haute (C6 : 4 → 6 en 50 s).
- **R-21** Objets laissés :
  - le PipelineRun, ses quatre TaskRuns et son PVC de 2 Gi sont **gardés**, comme pour C6 et la 07d. Leur uid est écrit au journal ;
  - le PVC occupera environ 1,2 Go sur `sc-build` : `image.tar`, le miroir et l'archive Go. Il s'ajoute aux PVC déjà gardés, dont celui de C6. Le disque de `sc-build` n'a jamais été lu, et R ne le lit pas ;
  - rien n'est retiré dans le cluster ni dans Zot.

### Branches d'échec, écrites d'avance

Chacune est une **décision** avec toi. Aucune ne touche à la politique de Zot ni à la liste de la porte.

- **Résolution refusée** (VerificationPolicy ou résolveur). C'est la première résolution réelle de `4e91e6d9` et `4a50d537` par le cluster. La raison est lue dans les conditions du PipelineRun et des TaskRuns ; les Events ne sont pas lus. Deux cas :
  - si c'est la pipeline `4e91e6d9` qui est refusée, le PipelineRun échoue sans pod ;
  - si c'est la tâche `4a50d537`, les pods de `prefetch` et de `preparer` auront probablement déjà tourné, et le PVC sera rempli.

  Dans les deux cas, rien n'est publié dans Zot.
- **Échec de `prefetch` ou de `construire`** (réseau, Kata, image) : rien n'est publié.
- **Publication refusée** (403 de `poc-images` sur un digest existant). Le digest construit se lit alors dans le journal de `construire`, ce qui donne le critère. Mais il n'y a **pas de provenance signée** de l'image publiée par la nouvelle pipeline.
- **Digest différent de `627a3614`** : écart. Les digests des couches sont lus dans le journal de `construire`, et comparés à E3 à E5, sans téléchargement. Le manifeste neuf reste sans étiquette (aucun compte n'a `delete`). `627a3614` et le deb en service ne sont pas touchés. **Aucune ancienne référence ne sort** de la liste.

## Temps

La ligne R d'[`estimation.md`](estimation.md) prévoit **2 h** (préparation, script, passage, consignation). Le cumul du chantier est de 3 h 56 min 42 s, pour un seuil de 44 h.

## Question (un seul envoi)

Lancer `reconstruction`. Cela couvre, et rien d'autre :

- dans l'espace `builds` : `kubectl create --dry-run=server` puis `create` du PipelineRun `r-16-builder-1` ;
- ce que Tekton crée pour lui :
  - son PVC de 2 Gi, gardé sur `sc-build` ;
  - ses **quatre pods** de tâches, dont **un pod Kata privilégié** (`construire`, root, tmpfs) ;
  - probablement le pod de l'affinity assistant (`coschedule: workspaces`), que Tekton crée et retire lui-même ;
- les lectures `get` (PipelineRun, TaskRuns, pods par l'étiquette `tekton.dev/pipelineRun`, dont l'`imageID` des pods, et PVC) et `logs` des pods de tâches. Ni `get events`, ni **aucun `delete`** ;
- la sortie du pod de `prefetch` vers `snapshot.debian.org` en 80, DNS compris ;
- la lecture de l'archive Go dans Zot par `preparer` ;
- l'écriture dans le vrai Zot par `publier-image` (compte `poc-images`), dans **`builds/builders/sbuild-debian13`**, par digest ;
- les **signatures de Chains** et leurs écritures `.att` et `.sig` ;
- l'**horodatage automatique** qui suit : le CronJob `horodatage` en service écrira les bundles des enveloppes neuves dans `horodatage/bundles` ;
- les lectures anonymes de Zot, et `cosign verify-attestation` avec la clé de Chains et la clé publique des tâches ;
- Grafana, compte auditeur : Loki (comptes seulement) et Prometheus.

Ni ssh, ni VM, ni téléchargement des couches. Le conseiller a relu ces prédictions après `baf3e497` ; leurs retouches (commit suivant) n'ont pas été relues. Le script sera écrit après l'accord, commité, relu par le conseiller, puis `sec` sera joué d'abord, avec arrêt fermé avant tout appel au cluster.

## Accord et passages

- Question posée à 20:27:49Z ; réponse « **Lancer R (Reco.)** » à 2026-12-06T20:29:04Z (heures lues dans le journal de la session).
- Correction de lecture : `pr_json` occupe les lignes 263 à **272** de `pipeline-go.sh` (accolade fermante comprise). La retouche `832f9410` l'avait ramené à 271 par erreur.
- Script [`r-reconstruction.sh`](r-reconstruction.sh) écrit après l'accord, commité (`d27f62b6`), relu par le conseiller, retouché et recommité (`94440ad5`) avant tout lancement. Les retouches :
  - le résultat `DIGEST_CONSTRUIT` du TaskRun `construire` est lu, pour que le critère reste lisible même si `publier` échoue ;
  - les attendus du rejeu et de V sont lus dès `sec` ;
  - les quatre tâches signées sont contrôlées dans `sec` ;
  - l'affichage des dépendances a des valeurs par défaut ;
  - les pièces sont gardées en cas d'écart.
- `sec` : [`r-reconstruction-sec.log`](r-reconstruction-sec.log), de 20:37:06Z à 20:37:07Z, conforme, hôte seul.
- `reconstruction` : [`r-reconstruction-reconstruction.log`](r-reconstruction-reconstruction.log), de 20:37:17Z à 20:43:24Z, **0 écart**. Le témoin, joué sur la provenance de PipelineRun actuelle (celle du rejeu du 01/12, par lecture) avec les valeurs de la 07d, est passé avant le `create`.

## Résultats

| Prédiction | Mesure | Verdict |
|---|---|---|
| R-1 à R-4 | fichier signé de C3 (sha256 de C3-9, signature acceptée), épingles `0af5fd86`, `4a50d537`, `b4635986` et `d21931f3`, aucune ancienne référence dans la pipeline ni dans les quatre tâches, graine pour image des deux tâches de C2, témoin `4e91e6d9`, rendu égal à celui de la 07d hors nom et bundle, Kata pour `construire` seule | conformes |
| R-5, R-6 | PipelineRun absent ; graine servie aux deux endroits ; `.att` 2 couches, 2 enveloppes vérifiées, `.sig` 1 (idem sous `plateforme/graines`) ; horodatage : 2 referrers | conformes |
| R-7 | témoin : 1 provenance de PipelineRun actuelle (rattachée au rejeu du 01/12 par lecture seulement : clé de Chains actuelle, pipeline `271dbb2f` ; son `invocationId` n'est pas rapproché de `s5-07d-builder-1`), qui cite la pipeline `271dbb2f`, les tâches `ee7e49ac`, `4dac0609`, `b4635986` et `d21931f3`, et l'amorce `7378260c` sous `amont/library/debian` ; aucun des nouveaux digests | conforme (arrêt fermé avant le `create`) |
| R-8 | dry-run serveur | admis |
| R-9 | `True|Succeeded`, 312 s d'après le statut du PipelineRun (création et fin vues par le script à 20:37:18Z et 20:42:32Z) | conforme |
| R-10 | quatre TaskRuns réussis sur `sc-build` ; Kata pour `construire` seule ; `prefetch` et `preparer` en parallèle ; image des étapes de `prefetch` et de `construire` = `plateforme/graines/sbuild-debian13@627a3614` ; `imageID` rapporté pour ces deux pods : **`builds/builders/sbuild-debian13@627a3614`**, Kata compris | conformes (`imageID` non prédit) |
| R-11 | `uid=65532`, instantané du 05/11, `apt 3.0.3 (amd64)`, `miroir : 199 paquets, 133065812 octets` (en 157 s, contre 36 s au rejeu du 01/12 et 343 s en V) | conformes |
| R-12 | E2 (archive Go), E3 (racine `999a0ae4`, chroot sans Go amont), E4 (chroot avec Go amont, `go1.26.11`, `tar 1.35`), E5 (couche `afb00709`, configuration `ff14a192`), E7 (`image.tar`, 984811520 octets) égaux au rejeu ; E8 dans les bornes (1202 Mo, 1604 Mo, `memory.peak` 2298408960) | conformes |
| **R-13** | `DIGEST_CONSTRUIT` = `IMAGE_DIGEST` = **`627a3614…`** : la graine est **reproduite** par la nouvelle pipeline ; `oras cp` de `publier-image` a réussi sur un digest déjà servi, relu ensuite (l'écriture d'un manifeste n'est pas distinguée : l'audit 0 → 15 n'est pas décomposé) ; PipelineRun et quatre TaskRuns signés par Chains | conforme |
| R-14 | `.att` : 2 → 4 couches, 4 enveloppes vérifiées, une seule à l'`invocationId` du PipelineRun (`0f34ada5-bc69-4d80-8550-851398b5237a`) ; mêmes `predicateType`, `buildType` et `builder.id` que le témoin ; sujet `627a3614` ; quatre tâches, dont `publier-image` avec `IMAGE_DIGEST` et `IMAGE_URL` ; `.sig` : 1 → 1 | conformes |
| R-15 | pipeline `4e91e6d9`, tâches `0af5fd86`, `4a50d537`, `b4635986` et `d21931f3`, archive Go, `outils-horodatage`, InRelease et graine `627a3614` cités ; la graine est citée sous **`builds/builders/sbuild-debian13`** seulement, le nom du sujet ; `7378260c`, `ee7e49ac`, `4dac0609` et `271dbb2f` absents (énoncé et contenus décodés) | conformes (nom prédit en confiance moyenne) |
| R-16 à R-18 | clé des tâches refusée ; les 2 enveloppes de R-6 restent ; `plateforme/graines` inchangé (`.att` 2, `.sig` 1) | conformes |
| R-19 | Loki : 27, 6, 3 et 3 lignes pour `construire`, `prefetch`, `preparer` et `publier` ; audit de Zot citant le dépôt : 0 → 15 ; disque 0,6127 → 0,6129 | conformes |
| R-20 | referrers d'horodatage : 2 → 4, relevé à 20:43:23Z, 51 s après la fin du PipelineRun | conforme |
| R-21 | PipelineRun (uid ci-dessus) et PVC `pvc-ee032c97ea` (uid `4992826b-1cf5-41be-a810-4706ad329f77`, 2Gi, `local-path`, propriétaire : le PipelineRun) gardés ; rien retiré | conforme |

**Critère.** La pipeline signée en C3, dont les tâches `prefetch` et `construire` ont la graine pour image, reconstruit **la graine elle-même**, au bit près : manifeste `627a3614`, couches et configuration égales. V l'avait montré par des pods d'essai ; R le montre par un PipelineRun signé, avec une provenance vérifiée par cosign. L'étape `apt-get install` hors ligne de `construire` n'a rien installé (« 0 newly installed »), ce qui confirme la lecture d'E0 : mmdebstrap est déjà dans la graine.

**Nom de la graine.** Comme prévu après C6, la provenance cite la graine sous le nom de son propre sujet (`builds/builders/sbuild-debian13@627a3614`), y compris pour le pod Kata. Le critère se lit par le digest : l'entrée et le sujet ont le même. Il ne se lit pas par le nom sur `sc-build`. Pourquoi le nœud rapporte ce nom n'est **pas lu** (hypothèse de C6 : `sc-build` tenait déjà ce contenu sous ce nom).

**Conditions du cadrage.** Les deux sont remplies : C6 a reproduit `e47f8719`, et R reproduit `627a3614`. D'après les réponses 1 et 2 du 05/12 ([`c-cadrage.md`](c-cadrage.md)), `prefetch-deb@4dac0609` et `construire-builder@ee7e49ac` **sortiront de la liste de la porte** à la pose unique de C4 et C5. Cette pose reste soumise à son propre accord : c'est un changement de politique.

**Accord.** Les appels au cluster sont restés dans la liste : dry-run, `create`, `get` du PipelineRun, des TaskRuns, des pods (`imageID` compris) et du PVC, `logs` des quatre pods de tâches. Le reste aussi : lectures anonymes de Zot, cosign, Grafana. Ni Events, ni `delete`, ni ssh, ni téléchargement de couche.

**Effets.** Zot porte deux enveloppes et deux bundles d'horodatage de plus sur `627a3614`, sous `builds/builders`. Aucun manifeste neuf, aucune étiquette déplacée. Au prochain `releve-zot.sh` de la 20, `att` passera de 2 à 4 pour ce sujet. Le PVC de R occupe environ 1,2 Go sur `sc-build`, calculé d'après les tailles du journal (`image.tar`, miroir, archive Go) ; le disque de `sc-build` n'est pas lu.

Suivant : C4 et C5 en un seul commit et une seule pose (liste de la porte, tables du rejeu, bloc 06), à préparer à sec.
