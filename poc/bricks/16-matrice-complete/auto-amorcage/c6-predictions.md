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
