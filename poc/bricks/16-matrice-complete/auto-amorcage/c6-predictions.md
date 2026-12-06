# Chantier d'auto-amorçage, C6 : prédictions

Préparé le 06/12/2026, à partir de 19:35:31Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et de l'hôte seulement. Aucune requête, ni Zot, ni cluster, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture**. Il a demandé quatre lectures (porte, relevé de la 20, `publier-fermeture`, ligne apt de V), **un seul** PipelineRun au nom neuf, et un seul envoi de question.

## Ce que fait C6

C6 rejoue la fermeture deb de sample-app **une fois**, par la pipeline signée en C3 (`tekton/pipelines/prefetch-deb-sample-app@5cdee245…`), dont la tâche `prefetch` a la graine pour image (`prefetch-deb@0af5fd86…`, C2). Le digest publié est comparé à la fermeture en service `builds/fermetures/sample-app-deb@e47f8719…`.

C'est la première des deux conditions du cadrage ([`c-cadrage.md`](c-cadrage.md), réponse 1 du 05/12) : `prefetch-deb@4dac0609` ne sortira de la liste de la porte, à la pose unique de C4 et C5, que si C6 reproduit `e47f8719` **et** si R reproduit `627a3614`.

C6 ne touche ni `taches.yml`, ni la ConfigMap de la porte, ni `rejeu-bloc.sh`, ni les 06, 07d, 08 et 09. Les PipelineRuns `s6-07d-fermeture-1` et `-2` du rejeu ne sont pas touchés.

## Lectures faites avant l'écriture

- **Porte** (`08-trust-plane/politique/porte/porte.rego`). Seules deux lignes lisent les attestations d'une fermeture :
  - la ligne 156 (`some att`), dans `_fermeture_prouvee` : **une** attestation conforme suffit ;
  - la ligne 192, dans `_motif` : un compte, écrit seulement dans le message d'un refus.

  La nouvelle attestation citera `prefetch-deb@0af5fd86`, hors de la liste jusqu'à C4. Elle ne satisfera donc pas la ligne 170 (`untrusted_task_refs` vide). Les attestations actuelles, qui citent `4dac0609`, restent. **Par lecture, le verdict du deb en service ne change pas entre C6 et la pose.** Ce n'est **pas mesuré** : le Job de la porte n'est pas joué en C6, mais en C4 et C5.
- **Relevé et KPI de la 20.**
  - `recalcul.py` (ligne 41) et `exportateur-zot.sh` (ligne 29) ne lisent que les produits `sample-app`, `sample-app-deb` et `sample-app-rpm`. La fermeture n'en fait pas partie : ces deux fichiers ne la comptent pas. Je n'ai pas relu les autres scripts de la 20 ni ses alertes.
  - `releve-zot.sh` (lignes 56 à 88, lancé à la main) liste chaque sujet de `builds/`, fermetures comprises, avec `att N` (couches de l'étiquette `.att`). Au prochain relevé, `att N` de `e47f8719` aura augmenté du delta mesuré en C6. `genre()` (`recalcul.py`, lignes 138 à 148) classe les dépendances des produits : il n'est pas concerné.
- **Horodatage automatique.** Le CronJob `horodatage` (`08-trust-plane/politique/horodatage-cronjob.yaml`, lignes 8 à 14 et 87 à 88) tourne chaque minute avec `PREFIXES=builds`. Il horodate les enveloppes neuves de chaque dépôt sous `builds/`, fermetures comprises, et écrit leurs bundles dans `horodatage/bundles` (`tsa/horodater.sh`, ligne 5). C6 déclenchera donc **une écriture automatique** dans Zot, par ce CronJob en service et son compte, après le PipelineRun. C'est le cas de chaque PipelineRun signé depuis la 08.
- **Autres lecteurs du catalogue** (`_catalog`, recherche dans le dépôt) : les scripts de la 16, `releve-zot.sh`, `recalcul.py`, `07a/plateforme.sh` et deux bancs. Ce sont des scripts lancés à la main. Le CronJob `rattrapage` (`politique/rattrapage.yaml`, lignes 1 à 5) ne crée des PipelineRuns que pour les commits de Forgejo : C6 n'en déclenche pas.
- **Scan périodique.** Le journal du rejeu (`07d/resultats/rejeu-bloc-go-amont-3/scan_periodique.log`) ne nomme que des CronJobs de produits (`scan-sample-app`, `scan-sample-app-deb`). Leur cible exacte n'est pas relue ici.
- **`publier-fermeture@7fa92ad3`** (script signé, `08-trust-plane/politique/taches/publier-fermeture.signee.yaml`, lignes 12 à 19 du script) :
  - poussée **par digest seulement** (`oras cp … "$DEPOT@$d"`), sans étiquette, avec le compte du Secret `zot-fermetures` ;
  - aucune étiquette ne bouge ;
  - si le digest est `e47f8719`, aucun manifeste neuf : les précédents sont le second PipelineRun du 26/11 et ceux du 01/12 ;
  - s'il diffère, un manifeste neuf sans étiquette reste dans Zot (aucun compte n'a `delete`), à côté de `e47f8719`, qui n'est pas touché.
- **Sortie réseau.** `08c-durcissement/politiques/cilium-sortie/prefetch-deb-sortie.yaml` choisit les pods par `tekton.dev/task: prefetch-deb` : DNS et port 80 vers les adresses publiques. La tâche de C2 garde ce nom. Lu dans le dépôt, pas dans le cluster : l'étiquette sera mesurée sur le pod.
- **VerificationPolicy.** Le motif `tekton/(tasks|pipelines)/[a-z0-9-]+` couvre les deux bundles (lu dans le dépôt en C3). C6 est leur **première résolution réelle** par le cluster.
- **apt et précédent de V.** V a joué dans le cluster un pod nu `essai-aa-prefetch` (`v-banc-banc.log`, lignes 10 à 13) : image graine, runc, étiquette `tekton.dev/task=prefetch-deb`, sur `sc-build`, avec sortie vers l'instantané. Il a lu `apt 3.0.3`, contre `apt 3.0.4` avec l'amorce au rejeu du 01/12 (`fermeture.log`, ligne 8). Le contenu du miroir ne dépend pas de la version d'apt : chaque fichier est vérifié par son sha256 (lecture du cadrage, après `5f2a6475`).
- **Enveloppes.** Le 26/11, deux passages ont laissé 4 enveloppes valides sur `e47f8719`, dont une seule par `invocationId` de PipelineRun (`fermeture-go-provenance.log`, lignes 2 et 3). Le rejeu du 01/12 a republié `e47f8719` deux fois, avec la clé de Chains actuelle. Le compte actuel **n'est pas lu** : il le sera avant le PipelineRun.
- **Forme du PipelineRun.** `pr_json` de `07d/fermeture-go.sh` (lignes 207 à 215) : espace `builds`, résolveur `bundles`, PVC de 1 Gi, compte `build`, nœud `zone=build`, sans Kata. Le rejeu l'extrait du script de la 07d (`rejeu-bloc.sh`, ligne 346, `extraire`). C6 fera de même : seuls le nom et le bundle changent.
- **Valeurs** lues dans les fichiers, jamais recopiées :
  - bundle de la pipeline : ligne `BUNDLE POUSSÉ prefetch-deb-sample-app` de `c3-pipelines-bundles.log` ;
  - `prefetch-deb` : ligne `BUNDLE POUSSÉ prefetch-deb` de `c2-taches-bundles.log` ;
  - fermeture attendue : `FERMETURE_ATTENDUE` de `07d/rejeu-bloc.sh` (ligne 88) ;
  - ancienne pipeline : `PIPE_FERMETURE` (ligne 86) ;
  - fichier signé : `pipelines/prefetch-deb-sample-app.signee.yaml`, sha256 de la ligne C3-9 de `c3-pipelines-signer.log`.

## Étapes du script (écrit après l'accord)

Script prévu : `c6-fermeture.sh`, journal `c6-fermeture-<étape>.log`, refus de tourner si le journal existe, ligne de fin à chaque étape.

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : valeurs, fichier signé, témoin dans un Zot jetable (127.0.0.1:5078, processus local, effacé), PipelineRun rendu sans appel au cluster ; arrêt fermé si un contrôle échoue | aucun (préparation) |
| `fermeture` | cluster (`builds`), Zot, Grafana : lectures avant, dry-run serveur, un PipelineRun, lectures après | **accord** : liste ci-dessous |

## Prédictions

### `sec` (hôte seul)

- **C6-1** Valeurs : une seule ligne `BUNDLE POUSSÉ` par nom dans les deux journaux. Le sha256 du fichier signé est égal à celui de C3-9, et `tkn pipeline verify` l'accepte avec la clé publique des tâches.
- **C6-2** Épingles du fichier signé, lues par nom de tâche : `prefetch` → `prefetch-deb@0af5fd86…` (égal à la ligne de C2), `publier` → `publier-fermeture@7fa92ad3…` (égal à `PF` de `fermeture-go.sh`). Aucune occurrence de `4dac0609` ni de `7378260c`.
- **C6-3** Témoin : le fichier signé, poussé dans le Zot jetable, redonne `5cdee245…`.
- **C6-4** PipelineRun rendu par `pr_json` extrait de `fermeture-go.sh`, comparé au rendu de la même fonction avec le nom `s6-07d-fermeture-1` et le bundle de la 07d. Le JSON ne diffère qu'en deux chemins : `metadata.name` et la valeur du paramètre `bundle`.

### `fermeture` (cluster, Zot, Grafana)

**Avant**
- **C6-5** Le PipelineRun `c6-16-fermeture-1` n'existe pas. `e47f8719` est servi en lecture anonyme.
- **C6-6** Couches de l'étiquette `.att` de `e47f8719` : compte `A` lu ; `cosign verify-attestation` (clé de Chains) en vérifie `A`. **Prédit : `A` = 4**, confiance moyenne (deux PipelineRuns au rejeu du 01/12, rien depuis par lecture). Couches de `.sig` : compte lu.
- **C6-7** Parmi les `A` enveloppes, celles de PipelineRun (sujet `e47f8719`, deux tâches) qui citent `prefetch-deb@4dac0609` : **2 prédites**, confiance moyenne.
- **C6-8** Dry-run serveur du PipelineRun : admis.

**PipelineRun**
- **C6-9** `c6-16-fermeture-1` réussit (`True|Succeeded`) en moins de 5 min. Le rejeu a mis 96 s et 41 s ; la borne est de 3600 s.
- **C6-10** Deux TaskRuns (`prefetch`, `publier`) réussis, pods sur `sc-build`, `runtimeClassName` vide.
  - Le pod de `prefetch` porte `tekton.dev/task=prefetch-deb`, et l'image de son conteneur d'étape est `plateforme/graines/sbuild-debian13@627a3614…`.
  - Le pod de `publier` a l'image `plateforme/outils-horodatage@c7bebae2…`.
- **C6-11** Journal de `prefetch` :
  - `uid=65532` et l'instantané `20261105T000000Z` ;
  - `apt 3.0.3`, confiance haute : mesuré par V dans le cluster, mais par un pod nu, pas par un TaskRun ;
  - `miroir : 158 paquets, 144073816 octets`, confiance haute.
- **C6-12** `IMAGE_DIGEST` du PipelineRun = `e47f8719…`. Confiance **haute, non mesurée avec la graine** (lecture du cadrage).
- **C6-13** Chains signe le PipelineRun (annotation `chains.tekton.dev/signed=true`).

**Après**
- **C6-14** `.att` : `A + 2` couches, toutes vérifiées par la clé de Chains. Confiance moyenne : le 26/11 a donné deux enveloppes par passage. Une seule a l'`invocationId` du nouveau PipelineRun (son uid, écrit au journal). `.sig` : compte relevé, **non prédit** (0 ou 1 couche de plus).
- **C6-15** Provenance de cet `invocationId`, champs lus par `_prefetch` (lignes 160 à 177) :
  - `predicateType`, `buildType` et `builder.id` égaux à ceux d'une enveloppe actuelle de C6-7 ;
  - sujet `builds/fermetures/sample-app-deb@e47f8719…` ;
  - deux tâches : `publier-fermeture`, dont les résultats `IMAGE_URL` et `IMAGE_DIGEST` valent le dépôt et `e47f8719`, et `prefetch-deb`.
- **C6-16** Dépendances résolues de cette provenance :
  - elle cite la pipeline `5cdee245`, `prefetch-deb@0af5fd86`, `plateforme/graines/sbuild-debian13@627a3614`, `publier-fermeture@7fa92ad3`, `plateforme/outils-horodatage@c7bebae2` et l'InRelease `0584fba3…` ;
  - elle ne cite ni `7378260c`, ni `4dac0609`, ni `83169ee0`.
- **C6-17** La clé des tâches est refusée sur ces attestations (témoin négatif).
- **C6-18** Les enveloppes de C6-7 restent : compte inchangé. C'est ce qui garde, par lecture, le verdict de la porte jusqu'à la pose.
- **C6-19** Grafana (compte auditeur) :
  - Loki : des lignes pour chacun des deux pods (`{espace="builds", pod=…}`, compte seulement) ;
  - audit de Zot citant `builds/fermetures/sample-app-deb` : hausse sur la fenêtre de C6 ;
  - Prometheus : `disque_utilise_ratio` de sc-stockage en hausse de moins de 0,001, puisque seules des attestations s'ajoutent et que les blobs sont dédupliqués. Si le digest différait, la hausse resterait sous un plafond d'environ 0,005 (144 Mo sur 31,5 Go) : les blobs identiques resteraient dédupliqués.
- **C6-20** Horodatage : dans les 5 min qui suivent la signature, les referrers de `e47f8719` dans `horodatage/bundles` (lecture anonyme) augmentent du nombre d'enveloppes neuves de C6-14, soit 2. Confiance moyenne : l'horodatage des fermetures n'a pas été relu.
- **C6-21** Objets laissés :
  - le PipelineRun, ses deux TaskRuns et son PVC (créé par Tekton depuis `volumeClaimTemplate`) sont **gardés**, comme pour les précédents de la 07d et du rejeu. Leur uid est écrit au journal ;
  - rien n'est retiré dans le cluster ni dans Zot.

### Branches d'échec, écrites d'avance

- **Résolution refusée** (VerificationPolicy ou résolveur) : PipelineRun en échec sans pod de `prefetch`, rien n'est écrit dans Zot. Arrêt, raison lue dans les conditions du PipelineRun et des TaskRuns (les Events ne sont pas lus), décision avec toi.
- **Échec de `prefetch`** (réseau ou image) : rien n'est publié. Arrêt et décision avec toi.
- **Digest différent de `e47f8719`** : écart. Le manifeste neuf reste sans étiquette ; `e47f8719` et le deb en service ne sont pas touchés. `4dac0609` reste dans la liste, et c'est une **décision** avec toi, comme pour V, pas une rallonge silencieuse.

## Temps

C n'est pas découpé dans [`estimation.md`](estimation.md) : 12 h pour C, dont le cadrage et C1 à C3 ont pris 1 h 46 min 50 s (38 min 17 s, 21 min 49 s, 32 min 31 s et 14 min 13 s, segments de l'estimation). Pour C6, je prévois **environ 1 h 30 min** (préparation, script, passage, consignation). Le cumul du chantier est de 3 h 32 min 6 s, pour un seuil de 44 h.

## Question (un seul envoi)

Lancer `fermeture`. Cela couvre, et rien d'autre :

- dans l'espace `builds` : `kubectl create --dry-run=server` puis `create` du PipelineRun `c6-16-fermeture-1` ;
- ce que Tekton crée pour lui : son PVC, ses deux pods de tâches et, par `coschedule: workspaces` (07d, `pipeline-go-predictions.md`, ligne 39), probablement le pod de l'affinity assistant, que Tekton crée et retire lui-même ;
- les lectures `get` (PipelineRun, TaskRuns et pods par l'étiquette `tekton.dev/pipelineRun`, PVC) et `logs` des pods de tâches. Ni `get events`, ni **aucun `delete`** ;
- la sortie du pod de `prefetch` vers `snapshot.debian.org` en 80, DNS compris ;
- l'écriture dans le vrai Zot par `publier-fermeture`, dans `builds/fermetures/sample-app-deb`, par digest ;
- les **signatures de Chains** et leurs écritures `.att` et `.sig` ;
- l'**horodatage automatique** qui suit : le CronJob `horodatage` en service écrira les bundles des enveloppes neuves dans `horodatage/bundles` ;
- les lectures anonymes de Zot, et `cosign verify-attestation` avec la clé de Chains et la clé publique des tâches ;
- Grafana, compte auditeur : Loki (comptes seulement) et Prometheus.

Ni ssh, ni VM. Le conseiller a relu ces prédictions après `b3a1728a` ; leurs retouches (commit suivant) n'ont pas été relues. Le script sera écrit après l'accord, commité, relu par le conseiller, puis `sec` sera joué d'abord, avec arrêt fermé avant tout appel au cluster.

## Accord et passages

- Question posée à 19:45:03Z ; réponse « **Lancer C6 (Reco.)** » à 2026-12-06T19:46:07Z (heures lues dans le journal de la session).
- Script [`c6-fermeture.sh`](c6-fermeture.sh) écrit après l'accord, commité (`21a2e87b`), relu par le conseiller, retouché et recommité (`c10d750e`) avant tout lancement : `set +e` après le `create`, contrôles C6-15 et C6-16 joués d'abord en témoin sur une provenance de C6-7, PVC lu par son nom, signature des TaskRuns attendue.
- `sec` : [`c6-fermeture-sec.log`](c6-fermeture-sec.log), de 19:55:13Z à 19:55:15Z, conforme, hôte seul.
- `fermeture` : [`c6-fermeture-fermeture.log`](c6-fermeture-fermeture.log), de 19:55:22Z à 19:59:23Z, **1 écart** (C6-16, nom de l'image ; voir ci-dessous). Le témoin, joué sur une provenance du rejeu du 01/12 (clé de Chains actuelle, pipeline `83169ee0` de la 07d), est passé avant le `create`.
- Lecture complémentaire, sous le même accord (`get pod` du TaskRun `prefetch`) : [`c6-lecture-imageid.log`](c6-lecture-imageid.log), à 19:59:55Z. Deux premiers essais ([`-passage1`](c6-lecture-imageid-passage1.log), [`-passage2`](c6-lecture-imageid-passage2.log)) sont partis sans le kubeconfig du PoC : kubectl a visé `localhost:8080`, refusé, et **aucune requête n'a atteint le cluster**.

## Résultats

| Prédiction | Mesure | Verdict |
|---|---|---|
| C6-1 à C6-4 | fichier signé de C3 (sha256 de C3-9, signature acceptée), épingles `0af5fd86` et `7fa92ad3`, témoin `5cdee245`, rendu égal à celui de la 07d hors nom et bundle | conformes |
| C6-5 à C6-7 | PipelineRun absent, `e47f8719` servi ; `.att` : 4 couches, 4 enveloppes vérifiées ; `.sig` : 1 couche ; 2 provenances de PipelineRun citent `4dac0609` | conformes |
| témoin | contrôles C6-15 et C6-16 sur une provenance de C6-7 (rejeu du 01/12, pipeline `83169ee0`) : `.content` décodable, tâches, résultats, image `amont/library/debian@7378260c` citée sous son nom | conforme (arrêt fermé avant le `create`) |
| C6-8 | dry-run serveur | admis |
| C6-9 | `True|Succeeded`, 187 s (créé à 19:55:23Z, fin à 19:58:32Z) | conforme |
| C6-10 | deux TaskRuns réussis sur `sc-build`, sans Kata ; `tekton.dev/task=prefetch-deb` ; image de l'étape = graine `627a3614` ; `publier` sur `outils-horodatage@c7bebae2` | conformes |
| C6-11 | `uid=65532`, `apt 3.0.3 (amd64)`, instantané du 05/11, `miroir : 158 paquets, 144073816 octets` (en 169 s, contre 24 s au rejeu du 01/12) | conformes |
| **C6-12** | `IMAGE_DIGEST` = **`e47f8719…`** : la fermeture en service est **reproduite** avec la graine pour image | conforme |
| C6-13 | PipelineRun et ses deux TaskRuns signés par Chains | conforme |
| C6-14 | `.att` : 4 → 6 couches, 6 enveloppes vérifiées, une seule à l'`invocationId` du PipelineRun (`4e19e97f-0dcc-41ce-8b31-79a7d0eab5fe`) ; `.sig` : 1 → 1 | conforme |
| C6-15 | `predicateType`, `buildType` et `builder.id` égaux à ceux d'une provenance du rejeu du 01/12 ; sujet `e47f8719` ; tâches `prefetch-deb@0af5fd86` et `publier-fermeture` (`IMAGE_DIGEST`, `IMAGE_URL`) | conformes |
| C6-16 | pipeline `5cdee245`, `prefetch-deb@0af5fd86`, `627a3614`, `7fa92ad3`, `c7bebae2`, InRelease cités ; `7378260c`, `4dac0609` et `83169ee0` absents (énoncé et contenus décodés) | conformes |
| **C6-16** | la graine est citée sous **`builds/builders/sbuild-debian13@627a3614`**, pas sous `plateforme/graines/sbuild-debian13` | **écart** (prédiction fausse) |
| C6-17, C6-18 | clé des tâches refusée ; les 2 provenances de C6-7 restent | conformes |
| C6-19 | Loki : 6 lignes pour le pod `prefetch`, 4 pour `publier` ; audit de Zot citant le dépôt : 0 → 15 ; disque 0,611 → 0,6116 | conformes |
| C6-20 | referrers d'horodatage : 4 → 6, relevé à 19:59:22Z, 50 s après la fin du PipelineRun | conforme |
| C6-21 | PipelineRun (uid ci-dessus) et PVC `pvc-4bee5b5689` (uid `3cf3ffa0-b9dc-40b7-bf7e-6c4fbe74c5e3`, propriétaire : le PipelineRun) gardés ; rien retiré | conforme |

**L'écart de C6-16.** La lecture complémentaire montre que le pod demande bien `plateforme/graines/sbuild-debian13@627a3614` (pod rendu, C6-10). Mais kubelet rapporte `imageID = sc-stockage.poc.test:5000/builds/builders/sbuild-debian13@sha256:627a3614…`, et le nom de la provenance concorde avec cet `imageID` (le mécanisme de Chains n'est pas lu). Le nœud `sc-build` tenait donc ce contenu sous ce nom-là. Pourquoi kubelet rapporte ce nom plutôt que `plateforme/graines`, sous lequel C2 a aussi tiré l'image (C2-11, `Pulling`), n'est **pas lu**. **Le digest est le bon** : c'est le même contenu, et la porte ne juge pas ce nom. Ma prédiction supposait que la provenance reprendrait le nom demandé par le pod : c'est faux sur un nœud qui a déjà l'image sous un autre nom.

**Conséquence pour R, écrite d'avance.** Le gain annoncé pour l'option 1 de la question 3 ([`c-cadrage.md`](c-cadrage.md)) ne tient pas tel quel : « la provenance de R citera `plateforme/graines/sbuild-debian13@627a3614` comme entrée, distincte du sujet ». Sur `sc-build`, la provenance de R citera **probablement** `builds/builders/sbuild-debian13@627a3614`, soit le nom de son propre sujet (le « point fixe » de l'option 2). Le critère de viabilité reste lisible par le digest calculé. Il ne se lirait par le nom que sur un nœud qui n'a jamais tiré l'image sous l'autre nom (hypothèse, non lue ; rien ne montre qu'un rejeu de zéro vide le cache d'images des nœuds). Cette limite entre dans les prédictions de R. Elle ne change ni C1, ni la liste de la porte, ni un verdict.

**Condition du cadrage.** La première condition du retrait de `prefetch-deb@4dac0609` est remplie : la nouvelle pipeline reproduit `e47f8719`. La seconde, `627a3614` reproduite par R, reste à mesurer. Jusqu'à la pose de C4 et C5, la nouvelle provenance cite une tâche hors liste ; les deux anciennes restent, et le verdict du deb en service ne change pas (lecture de `porte.rego`, ligne 156 ; non rejoué).

**Accord.** Les appels au cluster sont restés dans la liste : dry-run, `create`, `get` du PipelineRun, des TaskRuns, des pods et du PVC (par son nom), `logs` des deux pods de tâches. Le reste aussi : lectures anonymes de Zot, cosign, Grafana. Ni Events, ni `delete`, ni ssh. La lecture de l'imageID est un `get pod` de la liste, fait après le script, hors de lui : **écart de procédure**, car cette lecture n'était pas écrite d'avance dans le script.

**Effets.** Zot porte deux enveloppes et deux bundles d'horodatage de plus sur `e47f8719`. Au prochain `releve-zot.sh` de la 20, `att` passera de 4 à 6 pour ce sujet. Aucun manifeste neuf, aucune étiquette déplacée.

Suivant : R (reconstruction signée de la graine par la nouvelle pipeline `builder-sbuild`), à préparer à sec.
