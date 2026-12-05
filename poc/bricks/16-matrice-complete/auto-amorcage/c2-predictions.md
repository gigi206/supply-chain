# Chantier d'auto-amorçage, C2 : prédictions

Préparé le 05/12/2026, à partir de 22:36:45Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et de l'hôte seulement. Aucune requête, ni Zot, ni pod, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture**. Il a demandé quatre lectures (a à d, ci-dessous), l'ordre « signer, puis Zot jetable, puis vrai Zot », et deux envois de questions.

## Ce que fait C2

C2 refait les deux tâches de niveau 0 de la cascade ([`c-cadrage.md`](c-cadrage.md), fermeture transitive) avec la graine pour image :

| Tâche | Fichier signé actuel (source) | Bundle actuel | Nouveau fichier signé |
|---|---|---|---|
| `prefetch-deb` | `06-deb-sbuild/builder/prefetch-deb.signee.yaml` | `tekton/tasks/prefetch-deb@4dac0609` | `16-matrice-complete/auto-amorcage/taches/prefetch-deb.signee.yaml` |
| `construire-builder` | `07d-deb-go126/builder/construire-builder.signee.yaml` | `tekton/tasks/construire-builder@ee7e49ac` | `16-matrice-complete/auto-amorcage/taches/construire-builder.signee.yaml` |

Image nouvelle : `sc-stockage.poc.test:5000/plateforme/graines/sbuild-debian13@sha256:627a3614…`. Le digest sera lu dans l'index de la disposition de G1, par le nom de son `.att`, jamais recopié.

**Rendu** : le fichier signé actuel, dont seul `.spec.steps[0].image` change et dont l'annotation `tekton.dev/signature` est retirée. Le rendu ne part pas du gabarit : la règle 4 du cadrage (« seul le champ `image:` change ») se contrôle ainsi directement sur le contenu signé en service. Le gabarit de la 06 et celui de la 07d gardent leurs en-têtes, qui citent l'amorce. `tkn task sign` retire de toute façon les commentaires.

C2 ne touche ni `taches.yml`, ni la ConfigMap de la porte, ni les 06, 07d, 08 et 09 (C4 et C5). Les anciens bundles restent servis.

## Lectures faites avant l'écriture

- **(a) Ce que le rejeu compare.** Les tables `F_*` de `07d/rejeu-bloc.sh` (lignes 98 à 106) donnent, par fichier signé : chemin relatif à `poc/bricks`, dépôt, sha256 du fichier, digest attendu du bundle et étiquette. `republier` (lignes 163 à 188) contrôle le sha256 du fichier, la présence dans Zot de chaque référence citée, la liste revue pour `tekton/tasks/*`, puis exige que l'étiquette soit absente ou déjà sur le digest attendu (« jamais déplacé »). **Aucun gabarit n'est relu** : un fichier signé seul suffit, sous n'importe quel dossier de `poc/bricks`. La mesure 3 du cadrage (« sous ce dossier ») est lue ainsi : le dossier du chantier, `16-matrice-complete/auto-amorcage/taches/`, comme la 07d a écrit dans le sien sans toucher la 06.
- **(b) REUSE et contrôle des secrets.** `REUSE.toml` couvre `path = "**"` (ligne 7) : un `.signee.yaml` sans en-tête passe. `tools/secrets-depot.sh` cherche les secrets nommés des 08, 09, 07a, 07d, 10 et 17, et tout en-tête de clé privée seul sur sa ligne. Une signature `tekton.dev/signature` n'en contient pas. Par les dates de git : le script existe depuis le 03/11 (`a72d39e0`), et la signature de `construire-builder` de la 07d a été commitée le 26/11 (`399827ca`). **Retouché** après la relecture du conseiller (après `f5157910`) : que ce contrôle ait été lancé avant ce commit est une règle de la session, pas une lecture.
- **(c) Étiquettes.** Le rejeu emploie `07d` pour ces deux dépôts (`07d-4` pour la pipeline du deb). C2 prend l'étiquette neuve **`16`**. `07d` n'est jamais déplacée.
- **(d) Audit de Zot.** `zot.json` : `"log": {"level": "info", "audit": "/var/log/zot/audit.log"}`. Le dépôt ne relève que des écritures dans cet audit (08, 08c, 03). Qu'il consigne aussi les lectures n'est **pas mesuré** : le tirage par un nœud se lira par les Events et l'`imageID`, pas par l'audit.
- **Fuseau.** `tkn bundle push` donne un digest qui dépend du fuseau (`rejeu-bloc.sh`, ligne 61 : `TZ=Europe/Paris`, B5 du 01/12). Toutes les poussées de C2 se font sous ce fuseau.
- **Outils** (lus par `mise exec`) : `zot` 2.1.22, `tkn` 0.46.2, `crane` 0.20.6, `cosign` 3.1.4. `yq` vient de linuxbrew, comme pour les scripts de la 07d et V. Rien à installer. `yq` (v4.54.3) écrit désormais le contenu qui sera signé : sa version sera journalisée, et C2-2 et C2-3 contrôlent ce contenu.
- **Outils de la graine** (lus sur l'hôte, liste des membres de la couche racine `999a0ae4` de la disposition de G1) : `usr/bin/mmdebstrap`, `usr/bin/tar`, `usr/bin/sha256sum`, `usr/bin/id`, `usr/bin/bash`, `usr/bin/sh` et `usr/lib/apt/apt-helper` sont présents. Les scripts signés les emploient : `prefetch-deb`, `/usr/lib/apt/apt-helper` (ligne 9 du script) et `sha256sum` (ligne 15) ; `construire-builder`, `sha256sum` (ligne 26), `tar` (ligne 45) et `mmdebstrap` (ligne 50).
- **Limites par défaut de Tekton** : lues dans le dépôt (`08c-durcissement/politiques/tekton-defauts.yaml`, comme V et C1), pas dans le cluster.
- **Admission** (`08-trust-plane/politique/admission.yaml`, `pods-isolation`) : conteneur privilégié admis sous Kata seulement. V a fait admettre les deux formes de pod employées ici (`v-banc.sh`, `json_prefetch` ligne 168, `json_construire` ligne 193).

## Étapes du script (écrit après l'accord)

Script prévu : `c2-taches.sh`, journal `c2-taches-<étape>.log`, refus de tourner si le journal existe.

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : valeurs, rendu, contrôles C2-1 à C2-6, témoin dans un Zot jetable (127.0.0.1, processus local, effacé) | aucun (préparation) |
| `pods` | cluster : dry-run serveur, deux pods courts, lectures, retrait ; Loki par Grafana | **envoi 1** : pods et lectures nommées |
| `signer` | hôte : `tkn task sign` par la clé des tâches (lue par tkn, jamais affichée), contrôles, Zot jetable | **envoi 2** : signature |
| `bundles` | écriture dans le vrai Zot, compte `poc-ecriture` | **envoi 2** : écriture nommée |

## Prédictions

### `sec` (hôte seul)

- **C2-1** Sources : sha256 des deux fichiers signés actuels égaux à ceux des tables `F_TACHES` (`1cd6c3b7…`, `069453d3…`, lus dans `rejeu-bloc.sh`). Les deux signatures actuelles sont acceptées par `tkn task verify` avec la clé publique des tâches.
- **C2-2** Rendu : le JSON normalisé du rendu et celui de la source (annotation de signature exceptée, `resources: {}` retirées des deux côtés, règle de `builder-go.sh`) ne diffèrent **qu'en un chemin** : `.spec.steps[0].image`.
- **C2-3** Script : `.spec.steps[0].script` du rendu égal **au bit près** à celui de la source (`cmp`), pour chaque tâche. Une seule étape dans chaque tâche.
- **C2-4** Aucune occurrence de `7378260c` dans les deux rendus ; une occurrence exacte de la référence de la graine dans chacun.
- **C2-5** Témoin du Zot jetable, sous `TZ=Europe/Paris` : les deux fichiers signés actuels poussés par `tkn bundle push` donnent `sha256:4dac0609…` et `sha256:ee7e49ac…`, lus dans `taches.yml`. Cela valide la version de tkn, le fuseau et la source.
- **C2-6** Pods rendus, sans les créer : image lue par `yq` dans chaque rendu.
  - `essai-aa-c2-prefetch` : contexte de sécurité et étiquette de `json_prefetch` de V (runc, UID 65532, `tekton.dev/task=prefetch-deb`), limites par défaut de Tekton.
  - `essai-aa-c2-construire` : contexte de sécurité et étiquette de `json_construire` de V (Kata, privilégié, root, `tekton.dev/task=construire-builder`), mêmes limites que V.
  - Pour les deux : **un seul conteneur, sans initContainer, sans PVC ni workspace**, aucun volume hors des `emptyDir` exigés par la forme.
  - Commande courte : `id -u`, puis la présence des outils du script (`/usr/lib/apt/apt-helper` et `sha256sum` pour l'une, `mmdebstrap` et `tar` pour l'autre).

### `pods` (cluster, envoi 1)

V a déjà joué les deux scripts entiers avec ce digest. **La seule nouveauté est le chemin** `plateforme/graines/…`.

- **C2-7** Dry-run serveur des deux pods : admis.
- **C2-8** `essai-aa-c2-prefetch`, créé en premier : `Succeeded`, code 0, `id -u` = 65532, outils présents, sur `sc-build`, runtime vide (runc).
- **C2-9** `essai-aa-c2-construire`, créé après la fin du premier : `Succeeded`, code 0, `id -u` = 0, outils présents, sur `sc-build`, runtime `kata`.
- **C2-10** `imageID` des deux conteneurs : digest `627a3614…`. **Le nom de dépôt n'est pas prédit** : containerd peut rendre le premier nom connu du nœud (`builds/builders/…`, tiré par V).
- **C2-11** Raisons des Events (jamais le MESSAGE), confiance **moyenne** : le premier pod porte `Pulling` puis `Pulled`, car ce nom est neuf pour le nœud ; le second ne porte que `Pulled` (image déjà présente).
  - **Limite écrite d'avance** : `sc-build` a très probablement déjà les couches depuis V. Le pod prouve la résolution de `sc-stockage.poc.test` et le manifeste servi au nouveau chemin, pas le transfert des blobs.
- **C2-12** Lignes d'audit de Zot qui citent `plateforme/graines` dans Loki (Grafana, compte auditeur), comptées sur une même fenêtre avant les pods et après eux : **compte inchangé**, confiance moyenne. Une hausse dirait que l'audit consigne aussi les lectures : ce serait une lecture, pas un échec.
- **C2-13** Retrait : les deux pods absents à la fin, même en cas d'échec (`trap`). Aucun objet laissé dans le cluster.

### `signer` (hôte, envoi 2)

- **C2-14** Deux signatures neuves par `tkn task sign`, jamais refaites. Une signature déjà présente dans le cache est reprise telle quelle, avec son sha256 et sa date au journal.
- **C2-15** Chaque signature est acceptée par la clé publique. Une copie altérée (`set -eu` → `set -e`) est refusée.
- **C2-16** Contenu signé = rendu (comparaison normalisée). Contenu signé neuf et contenu signé ancien ne diffèrent qu'en `.spec.steps[0].image`.
- **C2-17** Zot jetable, `TZ=Europe/Paris` : témoin C2-5 rejoué, puis deux poussées de chaque bundle neuf au même digest. Ce digest prédit le vrai : il n'est **pas calculable avant la signature** (signature ECDSA aléatoire).
- **C2-18** Les deux fichiers sont écrits sous `auto-amorcage/taches/` seulement sans écart, avec leur sha256 au journal.

### `bundles` (vrai Zot, envoi 2)

- **C2-19** Avant : `tekton/tasks/prefetch-deb:16` et `tekton/tasks/construire-builder:16` absents (lecture anonyme).
- **C2-20** Deux poussées de chaque bundle par `poc-ecriture` sous `TZ=Europe/Paris` : même digest, égal au digest prédit en C2-17. Le fichier d'authentification est effacé à la sortie.
- **C2-21** Après : les étiquettes `16` sont relues en anonyme sur les nouveaux digests. Les étiquettes `07d` sont toujours sur `4dac0609` et `ee7e49ac`, qui restent servis.
- **C2-22** Catalogue comparé par ensemble : **aucun dépôt nouveau**, aucun disparu.
- **C2-23** Les lignes d'audit qui citent `tekton/tasks/prefetch-deb` et `tekton/tasks/construire-builder` sont en hausse.
- **C2-24** Disque de sc-stockage (`disque_utilise_ratio`), relevé juste avant et juste après les poussées : écart de 0,001 au plus (bundles de quelques Ko ; d'autres sessions écrivent aussi sur ce disque). L'alerte `DisqueStockagePlein` est à 0,8.
- **C2-25** `politique/porte/taches.yml` inchangé (`git diff` vide). La ConfigMap n'est ni lue ni touchée.

## Effets ailleurs, par lecture

- **Relevé de la 20** : `releve-zot.sh` compte les attestations par sujet. C2 ne pousse que des bundles, sans attestation, et n'ajoute aucun dépôt : aucune valeur du seuil ne change.
- **Rejeu de zéro** : rien ne change avant C5. Les tables `F_*` citent toujours les anciens fichiers.
- **Porte** : la liste ne connaît pas les bundles neufs avant C4. Aucun PipelineRun ne les emploie avant C3 et R.

## Règles du passage

- Valeurs lues dans les fichiers (digest de la graine, sha256 et digests attendus), jamais recopiées à la main.
- Arrêt fermé en `sec` et avant toute signature ou écriture si un contrôle échoue. Les écarts mesurés après une écriture sont comptés, pas rattrapés.
- La clé privée n'est jamais lue par la session (`test -s` seulement) : elle est passée à tkn.
- Journaux : chemins personnels remplacés par `~`, lignes jeton ou token masquées. Les journaux porteront `sc-stockage.poc.test` (liste de poussée).
- Dossier de travail : `~/.cache/supply-chain-poc/16/c2`, effacé à la fin, sauf les signatures du cache, gardées jusqu'aux bundles.

## Estimation

C n'est pas découpé par sous-jalon dans [`estimation.md`](estimation.md) : 12 h pour C, dont C1 a pris 21 min 49 s. Pour C2, je prévois **environ 2 h** (préparation, pods, signature, bundles). Le cumul du chantier est de 2 h 19 min 46 s, pour un seuil de 44 h.

## Accords demandés

**Envoi 1 (maintenant)** : lancer `pods`. Cela couvre, dans l'espace `builds` et pour ces deux pods seulement :
- `create` en dry-run serveur, puis `create` ;
- les lectures `get pod`, `logs`, et `get events` filtré sur ces deux pods (raisons seulement, jamais le MESSAGE) ;
- `delete` ;
- les lectures de Loki par Grafana, compte auditeur (C2-12).

Prometheus n'est lu qu'à l'étape `bundles` (C2-24). Le script sera écrit après l'accord, commité, relu par le conseiller, puis `sec` sera joué d'abord, avec arrêt fermé avant tout pod.

**Envoi 2 (après les pods)** : `signer` (deux signatures par la clé des tâches) et `bundles` (écriture dans le vrai Zot par `poc-ecriture`, étiquette `16`). La recommandation dépend du résultat des pods : cette question ne sera posée qu'après eux.

## Résultats de l'étape `pods` (passage du 05/12)

Réponse de l'envoi 1 : « **Lancer les pods (Reco.)** », 2026-12-05T22:50:31Z (heure lue dans le journal de la session). Script [`c2-taches.sh`](c2-taches.sh), relu par le conseiller après `37c2b9b2` puis corrigé (`44d83a66`). `sec` : [`c2-taches-sec.log`](c2-taches-sec.log), conforme ; le premier passage ([`c2-taches-sec-passage1.log`](c2-taches-sec-passage1.log)) s'est arrêté en C2-3 sur une parenthèse en trop dans le script, sans écart du contenu. `pods` : [`c2-taches-pods.log`](c2-taches-pods.log), de 22:56:26Z à 22:58:08Z, **0 écart**.

| N° | Mesure | Résultat |
|---|---|---|
| C2-1 à C2-6 | rendu, script au bit près, témoin du Zot jetable, pods rendus | conformes (`4dac0609` et `ee7e49ac` redonnés) |
| C2-7 | dry-run serveur | les deux pods admis |
| C2-8 | `essai-aa-c2-prefetch` (runc) | `Succeeded` vu 2 s après la création (sondage toutes les 2 s), code 0, `id -u` 65532, `apt-helper` et `sha256sum` présents, sur `sc-build` |
| C2-9 | `essai-aa-c2-construire` (Kata, privilégié) | `Succeeded` vu 9 s après la création, code 0, `id -u` 0, `mmdebstrap` et `tar` présents, sur `sc-build`, runtime `kata` |
| C2-10 | digest de l'`imageID` | `627a3614…` pour les deux |
| C2-11 | raisons des Events | premier pod : `Scheduled Pulling Pulled Created Started` ; second : `Scheduled Pulled Created Started` |
| C2-12 | lignes d'audit qui citent `plateforme/graines` | 19 avant, 19 après (et 19 consignées après C1) |
| C2-13 | retrait | aucun pod de C2 restant |

**Lectures**
- L'`imageID` porte le nom `builds/builders/sbuild-debian13@sha256:627a3614…`, celui que le nœud connaissait depuis V. Le nom n'était pas prédit, et il ne prouve pas à lui seul le chemin neuf.
- La raison `Pulling` du premier pod montre que kubelet a demandé le tirage de la référence neuve. Le second pod a trouvé l'image déjà présente sous ce nom. C'est la limite écrite en C2-11 : le chemin neuf est résolu, mais le transfert des blobs n'est pas prouvé. Le MESSAGE des Events n'a pas été lu.
- L'audit de Zot n'a pas bougé pendant ces tirages. C'est cohérent avec un audit des seules écritures, mais un seul passage ne le prouve pas.
- Le champ `image` de l'état des conteneurs vaut le digest de la configuration de la graine (`ff14a192…`, la configuration relevée en G1), et non la référence demandée.

**Accord** : les appels au cluster sont restés dans la liste de l'envoi 1 (dry-run, `create`, `get pod`, `logs`, `get events` filtré par nom et uid, `delete`), plus Loki par Grafana. Aucun écart d'accord.

**Suivant** : l'envoi 2 (signature, puis bundles dans le vrai Zot), à demander.

## Envoi 2 : compléments, avant la question

Ajoutés après la relecture du conseiller (après `7b6de2d0`), avant la question.

- **C2-26 Ordre.** `signer`, puis commit des deux fichiers signés et du journal de `signer`, puis `bundles`. Zot n'a pas de `delete` : un bundle poussé y reste, et son digest dépend des octets du fichier signé. `bundles` refuse si les fichiers de `taches/` ne sont pas suivis par git ou diffèrent de HEAD.
- **C2-27 Ce qui est signé est ce que les pods ont essayé.** `signer` refait le rendu et exige, pour chaque tâche, un sha256 égal à celui de la ligne « rendu … sha256 » de [`c2-taches-pods.log`](c2-taches-pods.log), lu dans le fichier : `5b2d2d4b…` pour `prefetch-deb`, `cf5dca14…` pour `construire-builder`.
- **C2-28 Digest prédit.** `bundles` relit le digest prédit dans le journal commité de `signer`, le recalcule dans le Zot jetable, et exige l'égalité avant la première poussée. Le digest n'est **pas connu avant la signature**.
- **C2-29 Reprise.** Une signature déjà dans le cache est reprise, jamais refaite. L'étiquette `16` doit être absente, ou déjà sur le digest prédit ; sinon, arrêt. « Absente » se lit sur `MANIFEST_UNKNOWN` ou `NAME_UNKNOWN` seuls, comme `present()` du rejeu.
- **Témoin négatif** : `set -eu` figure une fois dans chacun des deux scripts (lu par `yq`) : la copie altérée de C2-15 diffère donc bien.
- **Rodage** : le chemin de `signer` sera d'abord joué sans la clé, sur la paire actuelle (vérification, comparaison, copie altérée, Zot jetable), avant toute signature.
- **Disque** : C2-24 est lu par Grafana (Prometheus). `bundles` ne lit pas le disque par ssh, contrairement à `republier` du rejeu.

**Accord de l'envoi 2**, liste complète :
- deux signatures par la clé des tâches (`tkn task sign`, clé lue par tkn seul) ;
- les lectures anonymes du vrai Zot : étiquettes, digests, catalogue ;
- quatre poussées par `poc-ecriture` : deux par dépôt, sur `tekton/tasks/prefetch-deb` et `tekton/tasks/construire-builder`, étiquette `16` seulement ;
- Loki et Prometheus par Grafana, compte auditeur ;
- aucun appel au cluster, aucun ssh.

La poussée ne part que si `signer` est sans écart et commité.

## Résultats de l'envoi 2 (passage du 05/12)

Réponse : « **Signer et pousser (Reco.)** », 2026-12-05T23:04:18Z (heure lue dans le journal de la session). Le script a été complété, relu par le conseiller après `b3cec6c6`, puis retouché (`542dbdd3`) : première poussée exigée égale au digest prédit avant toute autre, JSON normalisé entier comparé, catalogue non vide exigé.

- **Rodage** sans la clé, sur la paire actuelle : [`c2-taches-repetition.log`](c2-taches-repetition.log), conforme. Le premier passage ([`c2-taches-repetition-passage1.log`](c2-taches-repetition-passage1.log)) était conforme lui aussi, mais il précédait la retouche : il a été rejoué pour roder les contrôles ajoutés.
- **`signer`** : [`c2-taches-signer.log`](c2-taches-signer.log), à partir de 23:08:55Z, **0 écart**. Les fichiers signés et le journal ont été commités (`70089a71`) avant toute écriture dans le vrai Zot.
- **`bundles`** : [`c2-taches-bundles.log`](c2-taches-bundles.log), de 23:09:10Z à 23:09:16Z (heure du fichier journal), **0 écart**.

| N° | Mesure | Résultat |
|---|---|---|
| C2-14 | signatures | deux signatures neuves, à 23:08:56Z |
| C2-15 | vérification | acceptées par la clé publique ; copies altérées refusées |
| C2-16 | contenu | signé = rendu (JSON normalisé entier et structure) ; seul `.spec.steps[0].image` diffère des signatures actuelles |
| C2-17 | Zot jetable | deux poussées au même digest : `prefetch-deb` `0af5fd86…`, `construire-builder` `4a50d537…` |
| C2-18 | fichiers | `taches/prefetch-deb.signee.yaml` (sha256 `37dbfb8f…`), `taches/construire-builder.signee.yaml` (sha256 `3a864cbf…`) |
| C2-19 | étiquette `16` avant | absente sur les deux dépôts |
| C2-20 | vrai Zot | première poussée égale au prédit, seconde au même digest, pour les deux ; authentification effacée |
| C2-21 | relectures anonymes | `16` sur les digests poussés ; `07d` toujours sur `4dac0609` et `ee7e49ac`, servis |
| C2-22 | catalogue | 162 dépôts ; aucun nouveau, aucun disparu |
| C2-23 | audit | 0 ligne avant, 9 après, sur les deux dépôts |
| C2-24 | disque | 0,7336 avant et après |
| C2-25 | `taches.yml` | inchangé |
| C2-26 à C2-29 | ordre, rendu essayé, digest prédit, reprise | conformes |

Les digests complets se lisent dans les journaux (`BUNDLE PRÉDIT`, `BUNDLE POUSSÉ`) : C3 et C5 les reliront là, jamais recopiés.

**Lectures**
- Le disque est à 0,7336 avant les poussées, contre 0,7324 après C1 : la hausse est venue entre les deux, et C2 n'y a rien ajouté de mesurable. Elle reste sous l'alerte (0,8).
- 162 dépôts au catalogue : 161 avant C1, plus `plateforme/graines/sbuild-debian13`.
- **Loki** (relevé après la relecture du conseiller, après `4edef4de`, à 23:11:58Z, par Grafana, compte auditeur, fenêtre depuis 22:55:00Z ; lecture couverte par l'accord de l'envoi 1) : 3 lignes pour `essai-aa-c2-prefetch` et 3 pour `essai-aa-c2-construire`, soit les trois lignes de sortie de chaque pod. Les journaux des pods sont donc consultables dans Grafana, bien qu'ils aient été retirés dès leur fin.
- **Disque** : la hausse de 0,7324 à 0,7336 entre C1 et C2 n'a pas de cause lue. Elle est à relever dans les prédictions de C6 et de R.
- **Heure de fin de `bundles`** : lue sur la date du fichier journal, faute de ligne de fin. Les scripts de C3 écriront une ligne de fin.

**Accord** : signatures, lectures anonymes de Zot, quatre poussées par `poc-ecriture` sur les deux dépôts et l'étiquette `16`, Loki et Prometheus par Grafana. Aucun appel au cluster, aucun ssh. Le Zot jetable est un processus local de l'hôte. Aucun écart d'accord.

**Effets** : la porte ne connaît pas encore les nouveaux bundles (C4). Aucun PipelineRun ne les emploie avant C3 et R. Le rejeu cite toujours les anciens fichiers (C5).

**Estimation** : C2, de 22:36:45Z à 23:09:16Z, soit 32 min 31 s ; cumul du chantier **2 h 52 min 17 s**, pour un seuil de 44 h. **Suivant : C3** (les pipelines `builder-sbuild` et `prefetch-deb-sample-app` re-signées avec les nouvelles tâches), à préparer à sec.
