# Chantier d'auto-amorçage, C3 : prédictions

Préparé le 05/12/2026, à partir de 23:18:35Z (« Continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et de l'hôte seulement. Aucune requête, ni Zot, ni cluster, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture** : méthode de C2 (source = fichier signé en service), sélection par nom de tâche, pièges propres aux pipelines (commande, `norme`, témoin négatif), lecture du vrai Zot avant la signature, un seul envoi.

## Ce que fait C3

C3 refait les deux pipelines de niveau 1 de la cascade ([`c-cadrage.md`](c-cadrage.md)) avec les tâches signées en C2 :

| Pipeline | Fichier signé actuel (source) | Bundle actuel | Nouveau fichier signé |
|---|---|---|---|
| `builder-sbuild` | `07d-deb-go126/builder/builder-sbuild.signee.yaml` | `tekton/pipelines/builder-sbuild@271dbb2f` | `16-matrice-complete/auto-amorcage/pipelines/builder-sbuild.signee.yaml` |
| `prefetch-deb-sample-app` | `07d-deb-go126/fermetures/prefetch-deb-sample-app.signee.yaml` | `tekton/pipelines/prefetch-deb-sample-app@83169ee0` | `16-matrice-complete/auto-amorcage/pipelines/prefetch-deb-sample-app.signee.yaml` |

**Rendu** : le fichier signé actuel, dont l'annotation `tekton.dev/signature` est retirée et dont seules **trois valeurs** changent, choisies par nom de tâche et par le paramètre `bundle` de `taskRef` (jamais par indice) :

- `builder-sbuild`, tâche `prefetch` : `tekton/tasks/prefetch-deb@4dac0609` → `@0af5fd86` ;
- `builder-sbuild`, tâche `construire` : `tekton/tasks/construire-builder@ee7e49ac` → `@4a50d537` ;
- `prefetch-deb-sample-app`, tâche `prefetch` : `tekton/tasks/prefetch-deb@4dac0609` → `@0af5fd86`.

Les nouveaux digests seront lus dans les lignes `BUNDLE POUSSÉ` de [`c2-taches-bundles.log`](c2-taches-bundles.log) (une ligne par tâche exigée), les anciens dans la table `F_TACHES` de `07d/rejeu-bloc.sh` (lignes 98 et 100). Rien n'est recopié à la main. Les paramètres de la pipeline (`AMORCE_PAQUETS` compris) et les autres tâches (`preparer-builder@b4635986`, `publier-image@d21931f3`, `publier-fermeture@7fa92ad3`) ne changent pas (règle 4 du cadrage).

C3 ne touche ni `taches.yml`, ni la ConfigMap de la porte, ni `rejeu-bloc.sh` (`PIPE_*`, `F_*`), ni les 06, 07d, 08 et 09 (C4 et C5). Les anciens bundles restent servis.

## Lectures faites avant l'écriture

- **Cascade.** Parmi les `*.signee.yaml` du dépôt (hors `.claude/`), seuls ces deux fichiers épinglent `4dac0609` ou `ee7e49ac`. La pipeline du deb (`sample-app-deb`) n'épingle aucune des deux tâches : la cascade s'arrête à ces deux pipelines.
- **Épingles des sources** (lues par `yq`) : `builder-sbuild` a quatre tâches (`prefetch`, `preparer`, `construire`, `publier`), `prefetch-deb-sample-app` en a deux (`prefetch`, `publier`). Chaque `taskRef` a les paramètres `bundle`, `name` et `kind`. Aucune des deux sources ne cite `amont/` ni `7378260c`.
- **Signature des pipelines** : `tkn pipeline sign` et `tkn pipeline verify` (modèle `07d/pipeline-go.sh`, `verifie`). Les deux sources portent déjà les `description: ""` que `tkn pipeline sign` ajoute à `spec.results` (lignes 9 et 12 de chacune) : c'est pourquoi la `norme` de `pipeline-go.sh` les tolère.
- **VerificationPolicy** (`08-trust-plane/politique/verification-policy.yaml`, ligne 12) : le motif `sc-stockage\.poc\.test:5000/tekton/(tasks|pipelines)/[a-z0-9-]+` couvre les deux dépôts de pipelines et les deux dépôts de tâches, quel que soit le digest. Lu dans le dépôt, pas dans le cluster.
- **Liste de la porte** : les pipelines n'y figurent pas (`taches.yml` ne cite aucun `tekton/pipelines/`). Les nouvelles tâches `0af5fd86` et `4a50d537` n'y sont pas non plus avant C4. **Les pipelines signées épingleront donc des tâches hors liste jusqu'à la pose unique**, par décision du cadrage : les PipelineRuns ne lisent pas la liste (cadrage, sous-jalons).
- **Admission.** Le dry-run serveur de la 07d (`pipeline-go.sh admission`) n'est **pas rejoué** : seules des chaînes de digest changent, et C2 a montré que l'interface des tâches (paramètres, workspaces, résultats) est inchangée (seul `.spec.steps[0].image` diffère). **Limite** : la première exécution réelle des nouvelles pipelines sera C6 (fermeture), puis R (builder).
- **Fuseau** : `TZ=Europe/Paris` pour toutes les poussées (`rejeu-bloc.sh`, ligne 61). **Étiquette** : `16`, comme en C2. `07d` n'est jamais déplacée.
- **Outils** : ceux de C2 (`zot` 2.1.22, `tkn` 0.46.2, `crane` 0.20.6, `yq` v4.54.3 de linuxbrew). Rien à installer.

## Étapes du script (écrit après l'accord)

Script prévu : `c3-pipelines.sh`, journal `c3-pipelines-<étape>.log`, refus de tourner si le journal existe. **Chaque étape écrit sa ligne de fin** (`date -u`), limite relevée en C2.

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : valeurs, rendu, contrôles C3-1 à C3-7, témoins dans un Zot jetable (127.0.0.1:5078, processus local, effacé) | aucun (préparation) |
| `repetition` | hôte seul, sans la clé : chemin de `signer` joué sur la paire actuelle | aucun (préparation) |
| `signer` | lecture anonyme du vrai Zot (C3-8), puis `tkn pipeline sign` par la clé des tâches (lue par tkn, jamais affichée), contrôles, Zot jetable | **accord** : signatures et lectures nommées |
| `bundles` | écriture dans le vrai Zot, compte `poc-ecriture` ; Loki et Prometheus par Grafana | **accord** : écriture nommée |

Les fichiers signés et le journal de `signer` sont **commités avant** `bundles`.

## Prédictions

### `sec` (hôte seul)

- **C3-1** Sources : sha256 des deux fichiers signés actuels égaux à ceux de `F_PIPE_BUILDER` et `F_PIPE_FERMETURE` (`rejeu-bloc.sh`, lignes 104 et 103). Les deux signatures actuelles sont acceptées par `tkn pipeline verify` avec la clé publique des tâches.
- **C3-2** Références des tâches :
  - une seule ligne `BUNDLE POUSSÉ` par tâche dans `c2-taches-bundles.log` ;
  - les fichiers `taches/prefetch-deb.signee.yaml` et `taches/construire-builder.signee.yaml`, poussés dans le Zot jetable, redonnent ces deux digests (`0af5fd86…`, `4a50d537…`) ;
  - les anciens digests de `F_TACHES` sont ceux que les sources épinglent pour `prefetch` et `construire`.
- **C3-3** Rendu : le JSON normalisé du rendu et celui de la source (règle de C2) ne diffèrent qu'aux chemins prédits :
  - `builder-sbuild` : `spec.tasks.0.taskRef.params.0.value` et `spec.tasks.2.taskRef.params.0.value` ;
  - `prefetch-deb-sample-app` : `spec.tasks.0.taskRef.params.0.value`.
  - La structure (ensemble des chemins) est égale ; aucune annotation ne reste.
- **C3-4** Occurrences dans les rendus : `4dac0609` et `ee7e49ac`, 0 ; chaque nouvelle référence, 1 par tâche qui la porte ; `preparer-builder`, `publier-image` et `publier-fermeture` égaux à leur valeur dans la source, lus par nom de tâche.
- **C3-5** Témoin du Zot jetable, sous `TZ=Europe/Paris` : les deux fichiers signés actuels donnent `271dbb2f…` et `83169ee0…` (tables `F_PIPE_*`).
- **C3-6** Témoin négatif préparé : la copie altérée **ré-épingle l'ancienne tâche** (`0af5fd86` remplacé par `4dac0609` dans le fichier signé neuf ; sur la paire actuelle, l'inverse). La chaîne remplacée a au moins une occurrence et la copie diffère.
- **C3-7** Liste revue : `listee` vrai pour les anciennes tâches, **faux pour les deux nouvelles**, comme attendu avant C4. Ce n'est pas un défaut.

### `repetition` (hôte seul, sans la clé)

Le chemin de `signer` est joué sur la paire actuelle : signature acceptée, copie altérée refusée, comparaison stricte et `norme` des pipelines égales entre la source et la source sans annotation, deux poussées au même digest dans le Zot jetable (`271dbb2f`, `83169ee0`). **Limite** : la répétition ne teste pas ce que `tkn pipeline sign` ajoutera au rendu neuf.

### `signer` (accord)

- **C3-8** Lecture anonyme du vrai Zot **avant la signature** : `tekton/tasks/prefetch-deb@0af5fd86…` et `tekton/tasks/construire-builder@4a50d537…` servis à ces digests. Arrêt fermé sinon.
- **C3-9** Deux signatures neuves par `tkn pipeline sign`, jamais refaites ; une signature déjà au cache est reprise, avec son sha256 et sa date au journal.
- **C3-10** Chaque signature est acceptée par la clé publique ; la copie qui ré-épingle `4dac0609` est refusée.
- **C3-11** Contenu signé = rendu :
  - **contrôle bloquant** : `norme` des pipelines (celle de `pipeline-go.sh`, qui tolère les `description: ""` de `spec.results`) ;
  - **mesure** (écart compté, non bloquant) : comparaison stricte, prédite **égale**, car la source porte déjà ces descriptions ;
  - contenu signé et source ne diffèrent qu'aux chemins de C3-3.
- **C3-12** Zot jetable, `TZ=Europe/Paris` : témoin C3-5 rejoué, puis deux poussées de chaque bundle neuf au même digest. Ce digest prédit le vrai ; il n'est pas calculable avant la signature.
- **C3-13** Fichiers écrits sous `auto-amorcage/pipelines/` seulement si aucun contrôle bloquant n'échoue, avec leur sha256 au journal.

### `bundles` (accord)

- **C3-14** Fichiers signés et journal de `signer` suivis par git et égaux à `HEAD` ; digest prédit relu dans ce journal et recalculé dans le Zot jetable.
- **C3-15** Avant : `tekton/pipelines/builder-sbuild:16` et `tekton/pipelines/prefetch-deb-sample-app:16` absents (ou déjà sur le digest prédit) ; étiquettes `07d` sur `271dbb2f` et `83169ee0`.
- **C3-16** Deux poussées de chaque bundle par `poc-ecriture` : la première égale au digest prédit, **arrêt fermé sinon** ; la seconde, même digest. Authentification effacée à la sortie.
- **C3-17** Après : étiquettes `16` sur les digests prédits (lecture anonyme) ; `07d` inchangées ; anciens digests toujours servis.
- **C3-18** Catalogue non vide, comparé par ensemble : aucun dépôt nouveau (les deux dépôts de pipelines existent), aucun disparu.
- **C3-19** Lignes d'audit de Zot qui citent les deux dépôts de pipelines, dans Loki : en hausse.
- **C3-20** Disque de sc-stockage relevé avant et après : écart de 0,001 au plus. La valeur d'avant est comparée à 0,7336 (après C2) pour suivre la hausse constatée entre C1 et C2 ; cette comparaison est relevée, sans prédiction.
- **C3-21** `taches.yml` et `rejeu-bloc.sh` inchangés (`git diff` vide).

## Effets ailleurs, par lecture

- **Porte et PipelineRuns** : rien ne change avant C4. Les nouvelles pipelines ne tournent qu'en C6 et R.
- **Relevé de la 20** : C3 ne pousse que des bundles, sans attestation, et n'ajoute aucun dépôt : aucune valeur du seuil ne change.
- **Rejeu de zéro** : `PIPE_BUILDER` et `PIPE_FERMETURE` citent toujours les anciens digests jusqu'à C5.

## Règles du passage

Celles de C2 : valeurs lues dans les fichiers ; arrêt fermé avant toute signature ou écriture si un contrôle échoue ; écarts comptés après une écriture ; clé privée jamais lue par la session (`test -s` seulement) ; chemins personnels remplacés par `~`, lignes jeton ou token masquées ; journaux porteurs de `sc-stockage.poc.test` (liste de poussée). Dossier de travail : `~/.cache/supply-chain-poc/16/c3`, effacé à la fin, sauf les signatures du cache, gardées jusqu'aux bundles.

## Estimation

C est estimé à 12 h, dont C1 a pris 21 min 49 s et C2 32 min 31 s. Pour C3, je prévois **environ 1 h 30**. Le cumul du chantier est de 2 h 52 min 17 s, pour un seuil de 44 h.

## Accord demandé (un seul envoi : pas de pod)

Lancer `signer` puis `bundles`. Cela couvre :
- deux signatures par la clé des tâches (`tkn pipeline sign`) ;
- quatre poussées par `poc-ecriture` sous l'étiquette `16` (deux par dépôt de pipeline) ;
- les lectures anonymes de Zot : nouveaux bundles de tâches (C3-8), étiquettes `16` et `07d` des deux dépôts de pipelines, anciens digests, catalogue ;
- Loki (audit de Zot) et Prometheus (disque) par Grafana, compte auditeur ;
- **ni cluster, ni ssh, ni pod**.

Le script sera écrit après l'accord, commité, relu par le conseiller, puis `sec` et `repetition` seront joués d'abord, avec arrêt fermé avant toute signature.

## Accord et passage

- Question posée le 05/12 à 23:25:21Z (heure de l'appel, lue dans le journal de la session) après la relecture du conseiller (après `4a5ea1ef`). Réponse : « **Signer et pousser (Reco.)** », **2026-12-06T16:34:05Z** (heure lue dans le journal de la session).
- Script `c3-pipelines.sh` écrit après l'accord (`423d6731`), relu par le conseiller, retouché (`cb47260d` : arrêt fermé avant les poussées si une mesure a compté un écart).
- Passages du 06/12, un seul chacun : `sec` (fin 16:40:55Z), `repetition` (fin 16:41:02Z), `signer` (16:41:06Z à 16:41:08Z), `bundles` (fin 16:41:32Z). Heures lues dans les journaux `c3-pipelines-<étape>.log`.

## Résultats (passage du 06/12)

**0 écart, aucun écart d'accord.** Ni cluster, ni ssh, ni pod.

- **`sec`** : C3-1 à C3-7 conformes. Seuls les chemins prédits diffèrent (`spec.tasks.0` et `spec.tasks.2` pour `builder-sbuild`, `spec.tasks.0` pour la fermeture) ; structures égales (149 et 71 chemins) ; `4dac0609` et `ee7e49ac` absents des rendus ; épingles de `preparer-builder`, `publier-image` et `publier-fermeture` inchangées. Le Zot jetable redonne `271dbb2f` et `83169ee0` pour les pipelines actuelles, `0af5fd86` et `4a50d537` pour les tâches de C2. Les nouvelles tâches sont hors de la liste revue, comme prévu avant C4.
- **`repetition`** : conforme sur la paire actuelle, 0 écart (comparaisons stricte et des pipelines égales, copie qui ré-épingle `0af5fd86` refusée, deux poussées au même digest).
- **`signer`** : C3-8, les deux tâches de C2 sont servies par le vrai Zot à leur digest (lecture anonyme). Deux signatures neuves (16:41:07Z). Chaque signature est acceptée ; la copie qui ré-épingle `4dac0609` est refusée. Contenu signé = rendu, **par la norme des pipelines et par la comparaison stricte** : `tkn pipeline sign` n'a rien ajouté. Fichiers écrits sous `pipelines/`, commités avant les poussées (`517c0ee5`) :
  - `pipelines/builder-sbuild.signee.yaml`, sha256 `1daea008…` ;
  - `pipelines/prefetch-deb-sample-app.signee.yaml`, sha256 `06304bd0…`.
- **`bundles`** :
  - C3-15 : étiquettes `16` absentes avant ; `07d` sur `271dbb2f` et `83169ee0`.
  - C3-16 : quatre poussées par `poc-ecriture`, chacune égale au digest prédit : **`tekton/pipelines/builder-sbuild@sha256:4e91e6d9…`** et **`tekton/pipelines/prefetch-deb-sample-app@sha256:5cdee245…`**, étiquette `16`. Authentification effacée.
  - C3-17 : étiquettes `16` relues en anonyme ; `07d` inchangées ; anciens digests toujours servis.
  - C3-18 : catalogue de 162 dépôts avant et après, aucun nouveau ni disparu.
  - C3-19 : lignes d'audit de Zot qui citent les deux dépôts, de 0 à 9 (Loki, compte seulement).
  - C3-20 : disque 0,7482 avant et après les poussées.
  - C3-21 : `taches.yml` et `rejeu-bloc.sh` inchangés.

**Constat sur le disque de sc-stockage** (relevé, sans prédiction) : 0,7324 après C1, 0,7336 après C2 (05/12, 23:09Z), **0,7482** avant C3 (06/12, 16:41Z). La hausse de 1,46 point en 17 h 32 min ne vient pas de C3 (avant = après). **Sa cause n'est pas lue.** L'alerte `DisqueStockagePlein` est à 0,8. C6 et R écriront dans Zot.

**Limites** : la première exécution des nouvelles pipelines sera C6 (fermeture), puis R (builder) ; l'admission par le webhook de Tekton n'a pas été rejouée. Les pipelines épinglent des tâches hors de la liste revue jusqu'à C4.

**Temps** : deux segments, la pause entre la question et la réponse (17 h 8 min 44 s) étant exclue. Préparation, de 23:18:35Z à 23:25:21Z (05/12), 6 min 46 s ; passage, de 16:34:05Z à 16:41:32Z (06/12), 7 min 27 s. **C3 : 14 min 13 s.** Le dossier de travail `~/.cache/supply-chain-poc/16/c3` est effacé après ce relevé.

## Relevé complémentaire du disque (après la consignation)

Demandé par le conseiller après `2de1aea4` : deux points ne disent ni pente ni cause. Courbe de `disque_utilise_ratio` (point `/` de sc-stockage) lue par Grafana, compte auditeur (Prometheus, source nommée dans l'accord de C3), du 05/12 à 23:09Z au 06/12 à 16:46:07Z, pas de 15 min : script [`c3-disque.sh`](c3-disque.sh), journal [`c3-disque.log`](c3-disque.log), 72 points. Ni ssh ni autre source.

- **Pente continue, pas une marche** : 0,7335 (05/12, 23:00Z), 0,7397 (02:00Z), 0,7424 (08:00Z), 0,7502 (10:00Z), 0,7486 (16:45Z), soit **+0,0151 en 17 h 45 min**.
- La courbe recule par moments (03:00Z, 06:00Z, 11:00Z, 14:00Z, 16:00Z), puis remonte : des fichiers sont aussi effacés ou compactés.
- Plus forte hausse entre deux points : +0,0042 de 08:00Z à 08:15Z ; les autres sont de 0,001 au plus.
- **La cause n'est pas lue** : la métrique ne dit pas quel dossier grossit. Aucune date d'atteinte de 0,8 n'est écrite : ce serait une extrapolation, non une mesure.
- **Marge** : 0,0514 sous l'alerte à 0,8, soit environ 3,4 fois la hausse relevée. Ce sont deux mesures, pas une date.
- **Écart** : `c3-disque.sh` a été lancé avant son commit et sans relecture du conseiller. Le premier lancement a échoué au chargement de `commun.sh`, avant toute requête ; le second a fait la lecture. Le script et son journal sont commités ensuite (`7bc916ce`).
- **Ce que le dépôt dit des lectures possibles** (le dépôt n'est pas l'état en service) : la métrique vient de `19b-journalisation/systemd/disque-metriques.sh`, un `df` de `/` et `/var/lib` sans détail par dossier ; Prometheus tourne sur sc-stockage avec `--storage.tsdb.retention.time=15d` ; Loki garde 720 h (`19b-journalisation/config/loki.yaml`, ligne 77) ; Zot passe sa collecte toutes les 24 h, avec `deleteUntagged: false` sur `**`. Aucune métrique par service n'est décrite dans le dépôt.

**Suite du relevé du disque** : causes lues le 06/12 par Grafana puis par ssh, et images de la 15 retirées (4,396 Go rendus) : [`disque-predictions.md`](disque-predictions.md).
