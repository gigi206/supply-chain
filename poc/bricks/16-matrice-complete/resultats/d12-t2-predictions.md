# Brique 16, Debian 12 : jalon T, envoi 2 (signature et bundles `16-d12`), prédictions

Préparé le 07/12/2026, à partir de 16:47:29Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt, de l'hôte et des fichiers du banc de T. Aucune requête au cluster, à Zot ou à une VM, aucune signature. Le conseiller a relu l'approche **avant l'écriture** : ordre imposé par les digests, portée du dry-run, paramètres comparés à l'octet, ordre d'exécution dans la pipeline, diff par nom de tâche, contenu signé, effets ailleurs.

Le banc de T ([`d12-t-predictions.md`](d12-t-predictions.md)) a joué les scripts entiers des deux copies dans des pods nus. **Il n'a pas exercé Tekton** : les paramètres neufs, le second résultat et le workspace `chroot` n'ont été ni validés ni substitués par Tekton. L'envoi 2 signe ce qui a été joué et le publie sous l'étiquette neuve `16-d12`. Il ne lance aucun PipelineRun : c'est le jalon B.

## Ce que fait l'envoi 2

| Objet | Source (non signée) | Nouveau fichier signé | Dépôt, étiquette |
|---|---|---|---|
| tâche `prefetch-deb` | [`debian12/taches/prefetch-deb.yaml`](../debian12/taches/prefetch-deb.yaml) | `debian12/taches/prefetch-deb.signee.yaml` | `tekton/tasks/prefetch-deb:16-d12` |
| tâche `construire-builder` | [`debian12/taches/construire-builder.yaml`](../debian12/taches/construire-builder.yaml) | `debian12/taches/construire-builder.signee.yaml` | `tekton/tasks/construire-builder:16-d12` |
| pipeline `builder-sbuild` | [`debian12/pipelines/builder-sbuild.yaml`](../debian12/pipelines/builder-sbuild.yaml) (écrite à sec, ci-dessous) | `debian12/pipelines/builder-sbuild.signee.yaml` | `tekton/pipelines/builder-sbuild:16-d12` |

Les étiquettes `16` (C2, C3) et `07d` ne sont jamais déplacées. Les trois dépôts existent déjà.

## Copie de la pipeline, écrite à sec

`debian12/pipelines/builder-sbuild.yaml` (831 lignes, sha256 `27561520…`) est produite depuis la pipeline en service, [`auto-amorcage/pipelines/builder-sbuild.signee.yaml`](../auto-amorcage/pipelines/builder-sbuild.signee.yaml) (bundle `4e91e6d9…` de C3), annotation de signature retirée. Le générateur est un fichier python du dossier de travail de la session, hors du dépôt. Il ne fait pas foi : la copie est jugée par le diff fermé de T2-3, que le script refera.

Le diff, relevé à sec par nom de tâche et par nom de paramètre ou de workspace (jamais par indice), est le suivant :

| Tâche | Chemins différents de la source | Contenu |
|---|---|---|
| `prefetch` (trixie) | 0 | inchangée : bundle `0af5fd86…`, même liste de 199 paquets |
| `prefetch-chroot` | nouvelle (13 chemins) | bundle de `prefetch-deb` (épingle **provisoire** `0af5fd86…`, remplacée à la signature) ; 5 paramètres ; workspace `sortie`, sous-chemin `bookworm` ; `runAfter: [prefetch]` |
| `preparer` | 0 | inchangée |
| `construire` | 8 | 5 paramètres neufs (`instantane-chroot`, `inrelease-chroot`, `instantane-securite`, `inrelease-securite`, `liste-chroot`), workspace `chroot` (`sortie`, sous-chemin `bookworm/miroir`), `runAfter` ; épingle **provisoire** `4a50d537…` inchangée, remplacée à la signature |
| `publier` | 1 | `image` : `…/builds/builders/sbuild-debian12` |

Hors des tâches : seule l'annotation de signature diffère ; `spec.results` et `spec.workspaces` sont égaux à la source.

**Les épingles provisoires** sont celles des tâches en service. Le dry-run porte sur des objets réels, et une substitution oubliée laisserait des épingles reconnaissables, ce que T2-18 refuse.

## Lectures faites avant l'écriture

- **Paramètres égaux au banc.** Les valeurs neuves viennent des fichiers d'environnement joués par le banc, encore présents dans `~/.cache/supply-chain-poc/16/t/` : `env-prefetch-chroot.json` (sha256 `734c08fa…`) et `env-construire.json` (sha256 `e2f1e72d…`). Ils sont comparés en JSON, jamais par `$(…)`, qui retire les fins de ligne.
  - Listes de bookworm : 17 837 octets **sans saut de ligne final**, la forme jouée par le banc. Elle est gardée.
  - Liste trixie : la pipeline en service porte 25 136 octets, **avec** saut de ligne final. Le banc l'avait jouée sans ce saut (25 135 octets, par `$(…)`). Les deux scripts sautent les lignes vides (`[ -n "$s" ] || continue`). La liste trixie reste celle du service ; cette différence de forme avec le banc est écrite ici et n'est pas jugée.
  - Les sept autres paramètres de `construire` sont égaux à ceux du banc, à ce saut de ligne près.
- **Croisement avec les tâches, par nom** : `prefetch-chroot` fournit les 5 paramètres déclarés (tous sans défaut) et le workspace `sortie`. `construire` fournit les 12 paramètres déclarés (tous sans défaut) et les 4 workspaces (`entrees`, `go`, `chroot`, `sortie`). `publier` lit `$(tasks.construire.results.DIGEST_CONSTRUIT)`, seul résultat de la copie.
- **Ordre d'exécution** (avis du conseiller) : le banc a joué `prefetch` puis `prefetch-chroot` en série. Le script trixie n'écrit que sous `miroir/` et ne nettoie pas la racine du workspace (lignes 7, 12, 25 et 38). Rien ne prouve pourtant que deux téléchargements parallèles tiennent dans le même volume. `prefetch-chroot` porte donc `runAfter: [prefetch]` : l'ordre signé est celui du banc. `construire` attend `prefetch`, `prefetch-chroot` et `preparer`.
- **Dépôt neuf de l'image** : `08-trust-plane/stockage/zot.json` (suivi par git ; ce n'est pas l'état en service) couvre `builds/**`. `poc-ecriture` et `poc-build` y ont `create` et `update` ; `poc-images` a `create` par digest seulement. `builds/builders/sbuild-debian12` est couvert par ce motif. La tâche `publier-image` lit le Secret `zot-images`, qui n'est pas lu (Secret). Le droit d'écrire ce dépôt neuf est donc jugé à B.
- **VerificationPolicy** : lue dans le dépôt par C3 (`taches-plateforme`, motif `tekton/(tasks|pipelines)/[a-z0-9-]+`, quel que soit le digest). Elle n'est pas relue dans le cluster.
- **Nom de la pipeline** : `metadata.name: builder-sbuild` et le dépôt `tekton/pipelines/builder-sbuild` sont gardés, comme le dessin le prévoit ([`d12-dessin.md`](d12-dessin.md), ligne 42 : « les noms des pipelines sont gardés aussi, comme en C3 »). La 20 range les dépendances d'une provenance par genre (`20-kpi/recalcul.py`, lignes 139 et 140 : une dépendance nommée `pipeline`), et non par nom de pipeline, d'après ces seules lignes. L'effet complet sur les lecteurs de la 20 n'est pas lu ; il sera jugé à B.
- **Digests des étiquettes `16` et `07d`** : lus dans les journaux de C2 et C3, jamais dans `rejeu-bloc.sh`, que C5 a réécrit. Pour `16` : lignes `BUNDLE POUSSÉ` de [`c2-taches-bundles.log`](../auto-amorcage/c2-taches-bundles.log) (79 et 82) et de [`c3-pipelines-bundles.log`](../auto-amorcage/c3-pipelines-bundles.log) (99). Pour `07d` : `c2-taches-bundles.log`, lignes 86 et 89, et `c3-pipelines-bundles.log`, ligne 88.
- **Modèle** : C2 (tâches) et C3 (pipelines), fusionnés : mêmes outils (`tkn` 0.46.2, `zot` 2.1.22, `crane` 0.20.6, `yq` v4.54.3), clé des tâches lue par tkn seul, `TZ=Europe/Paris` pour toute poussée, Zot jetable sur 127.0.0.1:5078.

## Étapes du script (écrit après l'accord)

Script prévu : `d12-t2.sh`, journaux `resultats/d12-t2-<étape>.log`, refus de tourner si le journal existe, ligne de fin `date -u` à chaque étape. Arrêt fermé avant toute signature ou écriture si un contrôle échoue. Comme C3 après sa retouche (`cb47260d`), **toute mesure en écart arrête avant la poussée qui suit** ; les écarts mesurés après une écriture sont comptés, pas rattrapés. Tout le local (`sec`, `repetition`) passe avant le premier appel au cluster.

| Ordre | Étape | Lieu | Accord |
|---|---|---|---|
| 1 | `sec` | hôte seul : T2-1 à T2-7 | aucun (préparation) |
| 2 | `repetition` | hôte, sans la clé : chemin de signature joué sur les fichiers signés en service | aucun (préparation) |
| 3 | `admission` | cluster : lectures et trois dry-run serveur, rien créé ; Loki par Grafana | **accord** |
| 4 | `signer-taches` | hôte : deux `tkn task sign`, Zot jetable | **accord** |
| — | commit des deux fichiers signés et du journal | session | — |
| 5 | `bundles-taches` | vrai Zot : quatre poussées | **accord** |
| — | commit du journal | session | — |
| 6 | `signer-pipeline` | lecture anonyme du vrai Zot, rendu, `tkn pipeline sign`, Zot jetable | **accord** |
| — | commit du fichier signé et du journal | session | — |
| 7 | `bundles-pipeline` | vrai Zot : deux poussées ; Loki et Prometheus par Grafana | **accord** |

**L'ordre est imposé par les digests.** La pipeline épingle les bundles des tâches, inconnus avant leur signature, une signature ECDSA étant aléatoire. Elle ne peut donc être rendue et signée qu'après la poussée des tâches et leur relecture dans le vrai Zot.

## Prédictions

### `sec` (hôte seul)

| N° | Prédiction |
|---|---|
| T2-1 | Sources : les sha256 des deux copies de tâches sont ceux de la ligne 2 de [`d12-t-banc.log`](d12-t-banc.log), lus dans le fichier. Les trois copies (deux tâches, une pipeline) sont suivies par git et égales à `HEAD` |
| T2-2 | Ancres : la pipeline en service a le sha256 de [`c3-pipelines-signer.log`](../auto-amorcage/c3-pipelines-signer.log) et sa signature est acceptée par `tkn pipeline verify` |
| T2-3 | Diff fermé de la copie de la pipeline contre la source, par nom (table ci-dessus) : 0, 13, 0, 8 et 1 chemins ; hors tâches, l'annotation seule |
| T2-4 | Croisement par nom : paramètres 5 sur 5 et 12 sur 12 ; workspaces égaux ; `DIGEST_CONSTRUIT` déclaré |
| T2-5 | Paramètres neufs égaux à l'octet (JSON) à ceux du banc. Les sha256 de `env-prefetch-chroot.json` et `env-construire.json` sont journalisés, et les valeurs redérivées par `valeurs()` de `d12-t.sh` (journaux de relevé et liste `66cb6aec…`) leur sont égales |
| T2-6 | `runAfter` : `prefetch-chroot` après `prefetch` ; `construire` après `prefetch`, `prefetch-chroot` et `preparer` |
| T2-7 | Témoins du Zot jetable : les tâches et la pipeline en service redonnent `0af5fd86…`, `4a50d537…` et `4e91e6d9…`, lus dans les lignes `BUNDLE POUSSÉ` des journaux de C2 et C3 |

### `admission` (cluster, accord)

**Portée** : le webhook de Tekton valide chaque objet seul : syntaxe, déclarations, et références `$(params…)`, `$(workspaces…)`, `$(results…)`, `$(tasks…)`. **Il ne résout pas les bundles** et ne dit donc rien de l'accord entre la pipeline et les tâches, que T2-4 juge sur l'hôte. Le dry-run de la pipeline porte sur la copie à épingles provisoires ; le rendu final n'en diffère que par les deux valeurs `bundle` (T2-18).

| N° | Prédiction | Confiance |
|---|---|---|
| T2-8 | Avant : ni Task `prefetch-deb` ni Task `construire-builder` ni Pipeline `builder-sbuild` dans `builds` (`get --ignore-not-found`, vide). **Autre issue** : un objet présent rend le dry-run `create` injugeable ; arrêt, rien n'est signé | moyenne |
| T2-9 | Trois `kubectl create --dry-run=server -n builds` : `task.tekton.dev/prefetch-deb`, `task.tekton.dev/construire-builder`, `pipeline.tekton.dev/builder-sbuild`. **Autre issue** : un refus arrête tout, rien n'est signé, la copie est corrigée et un nouveau passage est demandé | haute pour la pipeline (précédent de la 07d, `pipeline-go.sh admission`) ; moyenne pour les tâches (aucun précédent) |
| T2-10 | Après : toujours rien (`get --ignore-not-found`, vide) | haute |
| T2-10b | Traçabilité : les trois dry-run sont comptés dans l'audit de l'API de Kubernetes par Loki (Grafana, compte auditeur, compte seulement), relevé quelques minutes après, délai d'ingestion oblige. Un audit qui ignore les requêtes en dry-run serait une lecture, pas un échec | basse |

### `repetition` (hôte, sans la clé)

Le chemin de signature est joué sur les fichiers signés en service (tâches de C2, pipeline de C3) : signatures acceptées, copies altérées refusées, deux poussées au même digest dans le Zot jetable. **Limite** : la répétition ne teste pas ce que `tkn` ajoutera aux contenus neufs.

### `signer-taches` (accord)

| N° | Prédiction |
|---|---|
| T2-11 | Deux signatures neuves par `tkn task sign`, jamais refaites ; une signature déjà au cache est reprise avec son sha256 et sa date |
| T2-12 | Chaque signature est acceptée par la clé publique ; une copie altérée (`set -eu` → `set -e`) est refusée |
| T2-13 | Contenu signé = copie : la norme de C2 est le contrôle bloquant. La comparaison stricte est **relevée sans être comptée** : ses différences sont écrites au journal, sans prédiction d'égalité (la source est cette fois une copie non signée), et n'arrêtent pas le passage. Seule la norme peut arrêter |
| T2-14 | Zot jetable : deux poussées de chaque bundle au même digest, qui prédit le vrai. Fichiers écrits sous `debian12/taches/` seulement sans écart, sha256 au journal |

### `bundles-taches` (accord)

| N° | Prédiction |
|---|---|
| T2-15 | Avant (lecture anonyme) : `16-d12` absente des deux dépôts ; `16` sur `0af5fd86…` et `4a50d537…` ; `07d` sur `4dac0609…` et `ee7e49ac…`. Fichiers signés et journal de `signer-taches` suivis et égaux à `HEAD` ; digests prédits recalculés dans le Zot jetable |
| T2-16 | Deux poussées par dépôt par `poc-ecriture` : la première égale au digest prédit, **arrêt fermé sinon** ; la seconde au même digest. Authentification effacée à la sortie |
| T2-17 | Après : `16-d12` sur les digests prédits ; `16` et `07d` inchangées |

### `signer-pipeline` (accord)

| N° | Prédiction |
|---|---|
| T2-18 | Lecture anonyme du vrai Zot avant le rendu : les deux tâches servies sous `16-d12` aux digests des lignes `BUNDLE POUSSÉ` du journal commité. Rendu : la copie, dont seules les valeurs `bundle` de `prefetch-chroot` et de `construire` changent, choisies par nom de tâche. Diff rendu contre copie : ces deux chemins exactement. Dans le rendu, `0af5fd86` apparaît une fois (`prefetch` trixie), `4a50d537` jamais |
| T2-19 | Une signature neuve par `tkn pipeline sign`, acceptée ; la copie qui ré-épingle `4a50d537…` pour `construire` est refusée |
| T2-20 | Contenu signé = rendu par la norme des pipelines (contrôle bloquant). Comparaison stricte **relevée sans être comptée**, comme en T2-13. La source porte déjà les `description: ""` de `spec.results`, mais aucune égalité n'est prédite pour les éléments neufs |
| T2-21 | Zot jetable : deux poussées au même digest, qui prédit le vrai ; fichier écrit sous `debian12/pipelines/` seulement sans écart |

### `bundles-pipeline` (accord)

| N° | Prédiction |
|---|---|
| T2-22 | Avant : `builder-sbuild:16-d12` absente ; `16` sur `4e91e6d9…` ; `07d` sur `271dbb2f…`. Fichier et journal suivis et égaux à `HEAD` |
| T2-23 | Deux poussées par `poc-ecriture` : la première égale au digest prédit (arrêt fermé sinon), la seconde au même digest |
| T2-24 | Après : `16-d12` sur le digest prédit, `16` et `07d` inchangées. Catalogue non vide, comparé par ensemble avant `bundles-taches` et après `bundles-pipeline` : aucun dépôt nouveau, aucun disparu |
| T2-25 | Lignes d'audit de Zot qui citent les trois dépôts, dans Loki (Grafana, compte auditeur, compte seulement), relevées quelques minutes après la dernière poussée (délai d'ingestion) : en hausse |
| T2-26 | Disque de sc-stockage (`disque_utilise_ratio`, Prometheus par Grafana) avant `bundles-taches` et après `bundles-pipeline` : écart de 0,001 au plus |
| T2-27 | `politique/porte/taches.yml` et `07d/rejeu-bloc.sh` inchangés ; aucun objet créé dans le cluster |

### Arrêt entre les deux poussées, et reprise

Si le passage s'arrête après `bundles-taches` et avant `bundles-pipeline`, il laisse deux bundles de tâches sous `16-d12` que rien ne référence : aucune pipeline signée ne les épingle, aucun PipelineRun ne les emploie. Zot n'a pas de `delete` : ils restent. La reprise relance l'étape suivante. Une étiquette `16-d12` doit être absente, ou déjà sur le digest prédit, sinon c'est l'arrêt (règle de C2-29). Une signature déjà au cache est reprise, jamais refaite.

### Prix d'un défaut vu à B

**Ce qui sera signé n'a jamais été exécuté par Tekton** : le banc a joué les scripts dans des pods nus, et le dry-run ne résout pas les bundles. Un défaut que seul B révèlerait (substitution d'un paramètre, résultat, workspace, ordre, publication) ne se corrige pas en place, puisque `16-d12` ne se déplace jamais. Il coûterait une **étiquette neuve** (par exemple `16-d12-2`), trois signatures et six poussées de plus. Les bundles fautifs resteraient servis, sans référence.

## Effets ailleurs, par lecture

- **Porte** : la porte reste hors de cette brique. Les bundles neufs n'entrent dans aucune liste ici.
- **Rejeu de zéro** : les tables `F_*` et `PIPE_*` de `rejeu-bloc.sh` ignorent `16-d12`. Rien ne change pour le rejeu.
- **Chains** : la prise en compte du second résultat `INSTANTANE_SECURITE_ARTIFACT_INPUTS` dans la provenance n'est pas lue. **Limite, jugée à B.**
- **Relevé de la 20** : l'envoi 2 ne pousse que des bundles, sans attestation, et n'ajoute aucun dépôt. Aucune valeur du seuil ne change.
- **B** : volume du PipelineRun (environ 1,3 Go prévus, **extrapolation**), droit d'écrire `builds/builders/sbuild-debian12` et manifeste prédit `5b257f00…` : jugés à B.

## Estimation

L'envoi 2 est prévu à **environ 1 h 15**, préparation comprise, contre 32 min pour C2 et 14 min pour C3 (deux étapes de plus). Le temps de la 16 reste loin de l'estimation de 4 pw.

## Accord demandé (un seul envoi)

Lancer `admission`, `signer-taches`, `bundles-taches`, `signer-pipeline` et `bundles-pipeline`, dans cet ordre et avec arrêt fermé. Cela couvre :
- **cluster**, espace `builds`, rien d'autre :
  - `kubectl get task prefetch-deb construire-builder` et `kubectl get pipeline builder-sbuild`, avec `--ignore-not-found`, avant et après ;
  - trois `kubectl create --dry-run=server`, pour les deux tâches et la pipeline ;
- **trois signatures** par la clé des tâches : deux `tkn task sign` et un `tkn pipeline sign` ;
- **six poussées** par `poc-ecriture`, étiquette `16-d12` seulement, deux par dépôt : `tekton/tasks/prefetch-deb`, `tekton/tasks/construire-builder` et `tekton/pipelines/builder-sbuild` ;
- **lectures anonymes** du vrai Zot : étiquettes `16-d12`, `16` et `07d` des trois dépôts, et catalogue ;
- **Grafana**, compte auditeur : Loki (audit de Zot, audit de l'API de Kubernetes pour T2-10b) et Prometheus (disque) ;
- trois commits locaux intermédiaires, sans poussée git ;
- **ni pod, ni ssh, ni VM**.

Le script sera écrit après l'accord, commité, relu par le conseiller, recommité, puis `sec` et `repetition` seront joués d'abord.

**Autre option** : `admission` seule, après `sec` et `repetition`. Les signatures et les poussées feraient alors l'objet d'un second envoi, une fois le dry-run lu.

## Écart et relecture

- **Écart** : la copie de la pipeline a été écrite et commitée avec ces prédictions (`b1ab25d8`), avant tout accord. Les copies de T l'avaient été après l'accord de l'envoi 1. Mon annonce ne parlait que de prédictions. Elle n'a aucun effet hors du dépôt.
- **Relecture** : le conseiller a relu ces prédictions après `b1ab25d8`. Ses retouches sont faites ici : nom de la pipeline, digests lus dans les journaux de C2 et C3, comparaison stricte relevée sans compter, arrêt avant la poussée qui suit toute mesure en écart, local avant le cluster, traçabilité du dry-run, arrêt entre les poussées, prix d'un défaut vu à B. **Elles ne sont pas relues.**

## Accord

Question posée le 07/12 à 17:07:03Z ; réponse « **Tout lancer (Reco.)** », 2026-12-07T17:43:07Z (heures lues dans le journal de la session). Le script [`d12-t2.sh`](../d12-t2.sh) est écrit après l'accord, commité, puis relu par le conseiller avant tout lancement.

## Retouches du script après la relecture du conseiller (après `36b2ccd4`), avant tout lancement

- **Arrêt fermé d'une étape à l'autre** : chaque étape exige que le journal de chaque étape précédente soit suivi par git, égal à `HEAD` et terminé par sa ligne `# fin de l'étape`, écrite seulement sans écart. Les journaux de `sec`, `repetition` et `admission` sont donc commités avant `signer-taches`. `signer-pipeline` et `bundles-pipeline` exigent en plus que la copie de la pipeline ait le sha256 écrit au journal d'`admission`.
- **`get` en échec** : il est lu « illisible », jamais « absent ».
- **Lecture par digest retirée** de `signer-pipeline` : seule l'étiquette `16-d12` est lue, comme l'accord le nomme.
- **T2-3** : le `taskRef` de `prefetch-chroot` doit être égal à celui de `prefetch` (épingle provisoire).
- **T2-5** : la date d'écriture des fichiers d'environnement est journalisée, à comparer à la fenêtre du banc (12:49:02Z à 12:55:58Z).
- **T2-25** : un compte par dépôt, pour que la hausse de la pipeline ne soit pas masquée par celle des tâches.
- **Reprise des poussées** : `bundles-taches` et `bundles-pipeline` refusent de tourner si un premier passage a déjà été renommé. Toute poussée de plus dépasserait les six nommées : c'est une question au propriétaire, pas une relance.
- **Arrêt sur la norme** (T2-13, T2-20) après une signature : rien n'est écrit ni poussé, la signature reste au cache, et la norme n'est pas retouchée pour repasser. Décision du propriétaire.

**Lecture des politiques d'admission du dépôt** (avant `admission`) : aucune ne vise les Task ou les Pipeline. La ValidatingAdmissionPolicy `tekton-controleurs-builds` (08) vise les pods, PVC et StatefulSets créés par les contrôleurs. Celles de la 08c visent les jetons de comptes de service et les webhooks de Triggers. Les ClusterPolicy de Kyverno visent les pods, `taskruns`, `pipelineruns` et `stepactions`. **Autre issue, écrite d'avance** : un refus du dry-run qui viendrait d'une politique ou des droits, et non du webhook de Tekton, ne dirait rien des copies. Il arrêterait le passage et serait lu, sans rien modifier.

Ces retouches ne sont pas relues.

## Résultats (passage du 07/12)

**0 écart, aucun écart d'accord.** Sept étapes, un seul passage chacune, chaque journal commité avant l'étape suivante. Heures lues dans les journaux `d12-t2-<étape>.log`.

| Étape | Fin | Commit du journal | Résultat |
|---|---|---|---|
| `sec` | 17:53:03Z | `5652c065` | T2-1 à T2-7 conformes : diff fermé (0, 13, 0, 8 et 1 chemins), paramètres égaux au banc à l'octet et aux valeurs redérivées, `runAfter`, témoins `0af5fd86`, `4a50d537` et `4e91e6d9` redonnés |
| `repetition` | 17:53:10Z | `34448b10` | chemin de signature rodé sur les fichiers de C2 et C3 |
| `admission` | 17:53:30Z | `14bc151f` | T2-8 à T2-10 : rien avant, **trois dry-run serveur admis** (`task.tekton.dev/prefetch-deb`, `task.tekton.dev/construire-builder`, `pipeline.tekton.dev/builder-sbuild`, code 0, aucun avertissement), rien après. T2-10b : **3** lignes d'audit de l'API dans Loki (prédit 3, confiance basse) |
| `signer-taches` | 17:53:38Z | `f53d917e` | deux signatures neuves (17:53:37Z), acceptées, copies altérées refusées ; contenu signé = copie (norme, et stricte égale) ; script au bit près ; bundles prédits `c97c73d4…` et `fda4f065…` |
| `bundles-taches` | 17:53:50Z | `380e5f3b` | `16-d12` absente avant ; quatre poussées égales aux prédits ; `16` et `07d` inchangées |
| `signer-pipeline` | 17:53:58Z | `4ad5c160` | rendu : deux chemins exactement, par nom de tâche ; tâches lues sous `16-d12` dans le vrai Zot ; signature neuve (17:53:56Z), acceptée ; la copie qui ré-épingle `4a50d537` est refusée ; contenu signé = rendu (norme des pipelines, et stricte égale) ; bundle prédit `433eeb03…` |
| `bundles-pipeline` | 17:54:53Z | `facf6b97` | deux poussées égales au prédit ; `16` et `07d` inchangées ; catalogue : 162 dépôts, aucun nouveau ni disparu ; audit de Zot de 0 à 7 lignes pour chacun des trois dépôts ; disque `/` 0,4682 avant, 0,4678 après |

**Ce qui est publié** (digests complets dans les lignes `BUNDLE POUSSÉ` des journaux, jamais recopiés) :
- `tekton/tasks/prefetch-deb:16-d12` → `c97c73d4…`, fichier [`debian12/taches/prefetch-deb.signee.yaml`](../debian12/taches/prefetch-deb.signee.yaml) ;
- `tekton/tasks/construire-builder:16-d12` → `fda4f065…`, fichier [`debian12/taches/construire-builder.signee.yaml`](../debian12/taches/construire-builder.signee.yaml) ;
- `tekton/pipelines/builder-sbuild:16-d12` → `433eeb03…`, fichier [`debian12/pipelines/builder-sbuild.signee.yaml`](../debian12/pipelines/builder-sbuild.signee.yaml).

**Lectures**
- La comparaison stricte, relevée sans être comptée, est égale pour les trois contenus : `tkn` n'a rien ajouté.
- Le dry-run juge chaque objet seul. L'accord entre la pipeline et les tâches est jugé sur l'hôte (T2-4), pas par Tekton. **Ce qui est signé n'a toujours pas tourné sous Tekton** : c'est B.
- Le disque recule légèrement (0,4682 → 0,4678) pendant les poussées : d'autres écritures et effacements ont lieu sur ce disque.
- La porte reste hors de cette brique. Les tables du rejeu ignorent `16-d12`.

**Temps** : deux segments, la pause entre la question et la réponse étant exclue. Préparation, de 16:47:29Z à 17:07:03Z (19 min 34 s) ; script, relecture et passage, de 17:43:07Z à 17:54:53Z (11 min 46 s). **Envoi 2 : 31 min 20 s**, pour une estimation d'environ 1 h 15.

**Relectures** : le conseiller a relu les prédictions (après `b1ab25d8`) et le script (après `36b2ccd4`). Les retouches de `05361ce9` et de `f4844908` n'ont pas été relues avant le lancement ; cette consignation n'est pas relue.

**Suite : B**, premier PipelineRun de `builder-sbuild:16-d12`, lancé à la main comme R (dessin, ligne 114). Prédictions d'abord. À juger à B : l'exécution par Tekton (substitutions, second résultat, workspace `chroot`, ordre), la provenance de Chains (second résultat), le droit d'écrire `builds/builders/sbuild-debian12`, et le manifeste prédit `5b257f00…`.

## Complément après la relecture du conseiller (après `16920816`)

- **Début du passage** : 17:53:02Z, ligne 1 de [`d12-t2-sec.log`](d12-t2-sec.log). La chronologie portait d'abord 17:53:03Z, l'heure de fin de `sec` : corrigé. Le calcul du temps n'en dépendait pas.
- **Commits** : l'accord nommait trois commits locaux intermédiaires. Il y en a eu sept, un par journal, imposés par la garde entre étapes ajoutée après la relecture du script. Tous sont locaux ; rien n'est poussé sur git.
- **T2-25** : relevé quelques dizaines de secondes après la dernière poussée. La hausse est établie ; le total de 7 lignes par dépôt ne l'est pas (délai d'ingestion).
- **Dossiers de travail** : `~/.cache/supply-chain-poc/16/t2` (signatures du cache, réponses de Grafana, état initial) et `~/.cache/supply-chain-poc/16/t` (fichiers d'environnement du banc, dont les sha256 sont dans les journaux) sont effacés à 17:57:48Z. Aucune étape à venir ne les lit ; `d12-t2.sh` ne repassera pas, et le banc de T les recréerait.

Ce complément n'est pas relu.

